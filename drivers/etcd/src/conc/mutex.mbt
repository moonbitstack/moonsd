// Mutex: a distributed lock over v3lock or atomic CreateRevision CAS, held on a
// session's lease, with fencing token (`my_revision`) and scoped `with_lock`.

///|
/// A distributed mutex named `name`, held by the session's lease.
pub struct Mutex {
  client : @client.Client
  lease_id : Int64
  name : Bytes
  mut key : Bytes
  mut my_rev : Int64
}

///|
/// Build a mutex over `name`, using `session`'s lease to hold it.
pub fn Mutex::new(
  client : @client.Client,
  session : Session,
  name : Bytes,
) -> Mutex {
  Mutex::{ client, lease_id: session.lease_id(), name, key: b"", my_rev: 0L, }
}

///|
/// The fencing revision acquired when the mutex was locked, or `0` if unlocked.
pub fn Mutex::my_revision(self : Mutex) -> Int64 {
  self.my_rev
}

///|
/// The key held by this mutex, or empty bytes if unlocked.
pub fn Mutex::held_key(self : Mutex) -> Bytes {
  self.key
}

///|
/// Acquire the mutex via `v3lock`. Blocks until the lock is granted.
pub async fn Mutex::lock(self : Mutex) -> Unit raise @client.EtcdError {
  let resp = self.client.lock().lock(self.name, self.lease_id)
  self.key = resp.key
  self.my_rev = resp.header.revision
}

///|
/// Attempt to acquire the mutex without blocking using an atomic `CreateRevision == 0`
/// transaction. Returns `true` if acquired, `false` if already held.
pub async fn Mutex::try_lock(self : Mutex) -> Bool raise @client.EtcdError {
  let lock_key = self.name
  let resp = self.client
    .kv()
    .build_txn()
    .when(@client.cmp_create(lock_key, @moonetcd.CompareResult::Equal, 0L))
    .then_put(lock_key, b"", lease=self.lease_id)
    .else_get(lock_key)
    .commit()
  if resp.succeeded {
    self.key = lock_key
    self.my_rev = resp.header.revision
    true
  } else {
    false
  }
}

///|
/// Run `body` while holding the mutex, unlocking it when `body` returns or raises.
pub async fn[T] Mutex::with_lock(self : Mutex, body : async () -> T) -> T {
  self.lock()
  defer @async.protect_from_cancel(() => self.unlock() catch { _ => () })
  body()
}

///|
/// Release the mutex (a no-op if it is not held).
pub async fn Mutex::unlock(self : Mutex) -> Unit raise @client.EtcdError {
  if self.key.length() > 0 {
    let key = self.key
    self.key = b""
    self.my_rev = 0L
    if key == self.name {
      let _ = self.client
        .kv()
        .build_txn()
        .when(
          @client.cmp_lease(key, @moonetcd.CompareResult::Equal, self.lease_id),
        )
        .then_delete(key)
        .commit()
    } else {
      let _ = self.client.lock().unlock(key)
    }
  }
}
