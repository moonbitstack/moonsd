// Unit tests for conc primitives using an in-memory mock `Transport`.

///|
priv struct MemTransport {
  store : Map[Bytes, (Bytes, Int64, Int64, Int64)]
  mut rev : Int64
  mut next_lease : Int64
}

///|
fn MemTransport::new() -> MemTransport {
  { store: Map([]), rev: 1L, next_lease: 100L, }
}

///|
impl @client.Transport for MemTransport with fn unary(
  self,
  grpc_method,
  body,
  metadata~,
  timeout?,
) {
  let _ = (metadata, timeout)
  match grpc_method {
    "/etcdserverpb.Lease/LeaseGrant" => {
      let id = self.next_lease
      self.next_lease = self.next_lease + 1L
      @moonetcd.LeaseGrantResponse::{
        header: @moonetcd.ResponseHeader::{
          ..@moonetcd.ResponseHeader::empty(),
          revision: self.rev,
        },
        id,
        ttl: 30L,
        error: "",
      }.encode()
    }
    "/etcdserverpb.Lease/LeaseRevoke" =>
      @moonetcd.LeaseRevokeResponse::empty().encode()
    "/etcdserverpb.KV/Range" => {
      let req = @moonetcd.RangeRequest::decode(body) catch {
        _ =>
          raise @moonetcd.EtcdError::Refused({ code: 3, message: "bad range", })
      }
      let kvs : Array[@moonetcd.KeyValue] = []
      if req.range_end.length() == 0 {
        if self.store.get(req.key) is Some((v, cr, mr, lease)) {
          kvs.push(@moonetcd.KeyValue::{
            key: req.key,
            value: v,
            create_revision: cr,
            mod_revision: mr,
            version: 1L,
            lease,
          })
        }
      } else {
        self.store.each((k, info) => {
          if @moonetcd.has_prefix(k, req.key) {
            kvs.push(@moonetcd.KeyValue::{
              key: k,
              value: info.0,
              create_revision: info.1,
              mod_revision: info.2,
              version: 1L,
              lease: info.3,
            })
          }
        })
      }
      @moonetcd.RangeResponse::{
        header: @moonetcd.ResponseHeader::{
          ..@moonetcd.ResponseHeader::empty(),
          revision: self.rev,
        },
        kvs,
        more: false,
        count: kvs.length().to_int64(),
      }.encode()
    }
    "/etcdserverpb.KV/DeleteRange" => {
      let req = @moonetcd.DeleteRangeRequest::decode(body) catch {
        _ =>
          raise @moonetcd.EtcdError::Refused({ code: 3, message: "bad del", })
      }
      let mut deleted = 0L
      if self.store.get(req.key) is Some(_) {
        self.store.remove(req.key)
        deleted = 1L
        self.rev = self.rev + 1L
      }
      @moonetcd.DeleteRangeResponse::{
        header: @moonetcd.ResponseHeader::{
          ..@moonetcd.ResponseHeader::empty(),
          revision: self.rev,
        },
        deleted,
        prev_kvs: [],
      }.encode()
    }
    "/etcdserverpb.KV/Txn" => {
      let req = @moonetcd.TxnRequest::decode(body) catch {
        _ =>
          raise @moonetcd.EtcdError::Refused({ code: 3, message: "bad txn", })
      }
      let mut ok = true
      for cmp in req.compare {
        let cur = self.store.get(cmp.key)
        match cmp.target_union {
          CreateRevision(want) => {
            let got = match cur {
              Some((_, cr, _, _)) => cr
              None => 0L
            }
            if cmp.result == @moonetcd.CompareResult::Equal && got != want {
              ok = false
            }
          }
          ModRevision(want) => {
            let got = match cur {
              Some((_, _, mr, _)) => mr
              None => 0L
            }
            if cmp.result == @moonetcd.CompareResult::Equal && got != want {
              ok = false
            }
          }
          Lease(want) => {
            let got = match cur {
              Some((_, _, _, l)) => l
              None => 0L
            }
            if cmp.result == @moonetcd.CompareResult::Equal && got != want {
              ok = false
            }
          }
          _ => ()
        }
      }
      let ops = if ok { req.success } else { req.failure }
      let responses : Array[@moonetcd.ResponseOp] = []
      for op in ops {
        match op {
          RequestPut(p) => {
            self.rev = self.rev + 1L
            let cr = match self.store.get(p.key) {
              Some((_, old_cr, _, _)) => old_cr
              None => self.rev
            }
            self.store.set(p.key, (p.value, cr, self.rev, p.lease))
            responses.push(
              @moonetcd.ResponseOp::ResponsePut(@moonetcd.PutResponse::empty()),
            )
          }
          RequestDeleteRange(d) => {
            self.store.remove(d.key)
            self.rev = self.rev + 1L
            responses.push(
              @moonetcd.ResponseOp::ResponseDeleteRange(
                @moonetcd.DeleteRangeResponse::empty(),
              ),
            )
          }
          RequestRange(r) => {
            let kvs : Array[@moonetcd.KeyValue] = []
            if self.store.get(r.key) is Some((v, cr, mr, lease)) {
              kvs.push(@moonetcd.KeyValue::{
                key: r.key,
                value: v,
                create_revision: cr,
                mod_revision: mr,
                version: 1L,
                lease,
              })
            }
            responses.push(
              @moonetcd.ResponseOp::ResponseRange(@moonetcd.RangeResponse::{
                ..@moonetcd.RangeResponse::empty(),
                kvs,
              }),
            )
          }
          RequestTxn(_) => ()
        }
      }
      @moonetcd.TxnResponse::{
        header: @moonetcd.ResponseHeader::{
          ..@moonetcd.ResponseHeader::empty(),
          revision: self.rev,
        },
        succeeded: ok,
        responses,
      }.encode()
    }
    _ => raise @moonetcd.EtcdError::Refused({ code: 12, message: grpc_method, })
  }
}

///|
impl @client.Transport for MemTransport with fn collect(
  self,
  grpc_method,
  body,
  metadata~,
) {
  let _ = (self, grpc_method, body, metadata)
  []
}

///|
impl @client.Transport for MemTransport with fn watch(
  self,
  create,
  metadata~,
  group~,
) {
  let _ = (self, create, metadata, group)
  raise @moonetcd.EtcdError::Refused({ code: 12, message: "no watch", })
}

///|
impl @client.Transport for MemTransport with fn keep_alive(
  self,
  metadata~,
  group~,
) {
  let _ = (self, metadata, group)
  raise @moonetcd.EtcdError::Refused({ code: 12, message: "no ka", })
}

///|
impl @client.Transport for MemTransport with fn close(self) {
  let _ = self
}

///|
async test "conc: mutex try_lock, fencing revision, and unlock" {
  let mem = MemTransport::new()
  let client = @client.Client::of_transport(
    @moonetcd.default_client_config, mem,
  )
  let s1 = Session::new(client, 30L)
  let s2 = Session::new(client, 30L)
  let m1 = Mutex::new(client, s1, b"/lock/a")
  let m2 = Mutex::new(client, s2, b"/lock/a")
  assert_true(m1.try_lock())
  assert_true(m1.my_revision() > 0L)
  assert_false(m2.try_lock())
  m1.unlock()
  assert_true(m2.try_lock())
  assert_true(m2.my_revision() > 0L)
  m2.unlock()
  s1.close()
  assert_true(s1.is_expired())
}

///|
async test "conc: rwlock try_rlock allows multiple readers and blocks writer" {
  let mem = MemTransport::new()
  let client = @client.Client::of_transport(
    @moonetcd.default_client_config, mem,
  )
  let s1 = Session::new(client, 30L)
  let s2 = Session::new(client, 30L)
  let rw1 = RwLock::new(client, s1, b"/rw/a")
  let rw2 = RwLock::new(client, s2, b"/rw/a")
  assert_true(rw1.try_rlock())
  assert_true(rw2.try_rlock())
  rw1.runlock()
  rw2.runlock()
  assert_true(rw1.try_wlock())
  rw1.wunlock()
}

///|
async test "conc: apply_stm commits read-modify-write atomically" {
  let mem = MemTransport::new()
  let client = @client.Client::of_transport(
    @moonetcd.default_client_config, mem,
  )
  mem.store.set(b"/acct/a", (b"10", 1L, 1L, 0L))
  mem.store.set(b"/acct/b", (b"20", 1L, 1L, 0L))
  let (res, resp) = apply_stm(client, stm => {
    let a = stm.get(b"/acct/a").unwrap()
    let b = stm.get(b"/acct/b").unwrap()
    stm.put(b"/acct/a", b)
    stm.put(b"/acct/b", a)
    42
  })
  assert_eq(res, 42)
  assert_true(resp.succeeded)
  assert_eq(mem.store.get(b"/acct/a").unwrap().0, b"20")
  assert_eq(mem.store.get(b"/acct/b").unwrap().0, b"10")
}
