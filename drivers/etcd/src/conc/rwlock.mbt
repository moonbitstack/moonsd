// RwLock: fair, herd-free distributed reader-writer lock using `create_revision`
// ordering. Readers wait only on prior writers; writers wait only on the single
// closest predecessor key (reader or writer) with a lower `create_revision`.

///|
/// A distributed reader-writer lock backed by etcd keys under `prefix`.
pub struct RwLock {
  client : @client.Client
  lease_id : Int64
  prefix : Bytes
  mut rkey : Bytes
  mut wkey : Bytes
  mut my_rev : Int64
}

///|
/// Create an `RwLock` over `prefix`, bound to `session`'s lease.
pub fn RwLock::new(
  client : @client.Client,
  session : Session,
  prefix : Bytes,
) -> RwLock {
  RwLock::{
    client,
    lease_id: session.lease_id(),
    prefix,
    rkey: b"",
    wkey: b"",
    my_rev: 0L,
  }
}

///|
/// Fencing revision for the currently held read or write lock, or `0` if unlocked.
pub fn RwLock::my_revision(self : RwLock) -> Int64 {
  self.my_rev
}

///|
fn RwLock::role_key(self : RwLock, kind : String) -> Bytes {
  let suffix = "/\{kind}/\{self.lease_id}"
  let out : Array[Byte] = []
  for b in self.prefix {
    out.push(b)
  }
  for c in suffix.to_array() {
    out.push(c.to_int().to_byte())
  }
  Bytes::from_array(out)
}

///|
fn RwLock::kind_prefix(self : RwLock, kind : String) -> Bytes {
  let suffix = "/\{kind}/"
  let out : Array[Byte] = []
  for b in self.prefix {
    out.push(b)
  }
  for c in suffix.to_array() {
    out.push(c.to_int().to_byte())
  }
  Bytes::from_array(out)
}

///|
/// Wait until `key` is deleted, watching from `start_rev`.
async fn RwLock::wait_delete(
  self : RwLock,
  key : Bytes,
  start_rev : Int64,
) -> Unit raise @client.EtcdError {
  @async.with_task_group(g => {
    let req = @moonetcd.WatchCreateRequest::{
      ..@moonetcd.WatchCreateRequest::empty(),
      key,
      start_revision: start_rev,
    }
    let chan = self.client.watch().watch_create(g, req)
    defer chan.cancel()
    for ;; {
      match chan.next() {
        None => return
        Some(resp) =>
          for ev in resp.events {
            if ev.event_type == @moonetcd.EventType::Delete {
              return
            }
          }
      }
    }
  }) catch {
    @moonetcd.EtcdError::Refused(s) => raise @moonetcd.EtcdError::Refused(s)
    @moonetcd.EtcdError::Compacted(r) => raise @moonetcd.EtcdError::Compacted(r)
    @moonetcd.EtcdError::FutureRev(r) => raise @moonetcd.EtcdError::FutureRev(r)
    other =>
      raise @moonetcd.EtcdError::Refused({
        code: 14,
        message: other.to_string(),
      })
  }
}

///|
/// Find the key with the largest `create_revision` strictly less than `limit`.
fn closest_before(
  kvs : Array[@moonetcd.KeyValue],
  limit : Int64,
) -> @moonetcd.KeyValue? {
  let mut best : @moonetcd.KeyValue? = None
  for kv in kvs {
    if kv.create_revision < limit {
      match best {
        None => best = Some(kv)
        Some(prev) =>
          if kv.create_revision > prev.create_revision {
            best = Some(kv)
          }
      }
    }
  }
  best
}

///|
/// Register a read or write waiter key if not already present, returning its create revision.
async fn RwLock::register(
  self : RwLock,
  key : Bytes,
) -> (Int64, Int64) raise @client.EtcdError {
  let resp = self.client
    .kv()
    .build_txn()
    .when(@client.cmp_create(key, @moonetcd.CompareResult::Equal, 0L))
    .then_put(key, b"", lease=self.lease_id)
    .else_get(key)
    .commit()
  if resp.succeeded {
    (resp.header.revision, resp.header.revision)
  } else {
    let mut rev = resp.header.revision
    if resp.responses.length() > 0 {
      if resp.responses[0] is @moonetcd.ResponseOp::ResponseRange(rr) &&
        rr.kvs.length() > 0 {
        rev = rr.kvs[0].create_revision
      }
    }
    (rev, resp.header.revision)
  }
}

///|
/// Acquire a shared read lock. Blocks only on writers created before this reader.
pub async fn RwLock::rlock(self : RwLock) -> Unit raise @client.EtcdError {
  let key = self.role_key("read")
  let (my_rev, _) = self.register(key)
  let wprefix = self.kind_prefix("write")
  for ;; {
    let writers = self.client.kv().get_prefix(wprefix)
    match closest_before(writers.kvs, my_rev) {
      None => {
        self.rkey = key
        self.my_rev = my_rev
        return
      }
      Some(pred) => self.wait_delete(pred.key, writers.header.revision + 1L)
    }
  }
}

///|
/// Attempt to acquire a shared read lock without blocking.
pub async fn RwLock::try_rlock(self : RwLock) -> Bool raise @client.EtcdError {
  let key = self.role_key("read")
  let (wstart, wend) = @moonetcd.prefix_range(self.kind_prefix("write"))
  let resp = self.client
    .kv()
    .build_txn()
    .when(
      @client.cmp_create(
        wstart,
        @moonetcd.CompareResult::Equal,
        0L,
        range_end=wend,
      ),
    )
    .then_put(key, b"", lease=self.lease_id)
    .commit()
  if resp.succeeded {
    self.rkey = key
    self.my_rev = resp.header.revision
    true
  } else {
    false
  }
}

///|
/// Release a held read lock.
pub async fn RwLock::runlock(self : RwLock) -> Unit raise @client.EtcdError {
  if self.rkey.length() > 0 {
    let key = self.rkey
    self.rkey = b""
    self.my_rev = 0L
    let _ = self.client
      .kv()
      .delete_range(@moonetcd.DeleteRangeRequest::{
        key,
        range_end: b"",
        prev_kv: false,
      })
  }
}

///|
/// Acquire an exclusive write lock. Watches only the single closest predecessor key.
pub async fn RwLock::wlock(self : RwLock) -> Unit raise @client.EtcdError {
  let key = self.role_key("write")
  let (my_rev, _) = self.register(key)
  let rprefix = self.kind_prefix("read")
  let wprefix = self.kind_prefix("write")
  for ;; {
    let all : Array[@moonetcd.KeyValue] = []
    let readers = self.client.kv().get_prefix(rprefix)
    let writers = self.client.kv().get_prefix(wprefix)
    for kv in readers.kvs {
      all.push(kv)
    }
    for kv in writers.kvs {
      all.push(kv)
    }
    let watch_from = if readers.header.revision > writers.header.revision {
      readers.header.revision + 1L
    } else {
      writers.header.revision + 1L
    }
    match closest_before(all, my_rev) {
      None => {
        self.wkey = key
        self.my_rev = my_rev
        return
      }
      Some(pred) => self.wait_delete(pred.key, watch_from)
    }
  }
}

///|
/// Attempt to acquire an exclusive write lock without blocking.
pub async fn RwLock::try_wlock(self : RwLock) -> Bool raise @client.EtcdError {
  let key = self.role_key("write")
  let (start, end) = @moonetcd.prefix_range(self.prefix)
  let resp = self.client
    .kv()
    .build_txn()
    .when(
      @client.cmp_create(
        start,
        @moonetcd.CompareResult::Equal,
        0L,
        range_end=end,
      ),
    )
    .then_put(key, b"", lease=self.lease_id)
    .commit()
  if resp.succeeded {
    self.wkey = key
    self.my_rev = resp.header.revision
    true
  } else {
    false
  }
}

///|
/// Release a held write lock.
pub async fn RwLock::wunlock(self : RwLock) -> Unit raise @client.EtcdError {
  if self.wkey.length() > 0 {
    let key = self.wkey
    self.wkey = b""
    self.my_rev = 0L
    let _ = self.client
      .kv()
      .delete_range(@moonetcd.DeleteRangeRequest::{
        key,
        range_end: b"",
        prev_kv: false,
      })
  }
}

///|
/// Run `body` while holding a shared read lock.
pub async fn[T] RwLock::with_rlock(self : RwLock, body : async () -> T) -> T {
  self.rlock()
  defer @async.protect_from_cancel(() => self.runlock() catch { _ => () })
  body()
}

///|
/// Run `body` while holding an exclusive write lock.
pub async fn[T] RwLock::with_wlock(self : RwLock, body : async () -> T) -> T {
  self.wlock()
  defer @async.protect_from_cancel(() => self.wunlock() catch { _ => () })
  body()
}
