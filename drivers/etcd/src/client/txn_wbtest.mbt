// Unit tests for TxnBuilder, WatchChan fragment/compaction handling,
// UNAUTHENTICATED re-auth retry, sync_endpoints, and Maintenance::snapshot_to.

///|
priv struct FakeWatchStream {
  replies : Array[WatchResponse]
  mut idx : Int32
  mut closed : Bool
}

///|
impl WatchStream for FakeWatchStream with fn next(self) {
  if self.closed || self.idx >= self.replies.length() {
    return None
  }
  let r = self.replies[self.idx]
  self.idx = self.idx + 1
  Some(r)
}

///|
impl WatchStream for FakeWatchStream with fn close(self) {
  self.closed = true
}

///|
priv struct MockTransport {
  handler : (String, Bytes, Array[@header.Header]) -> Bytes raise EtcdError
  stream_replies : Array[Bytes]
  watch_replies : Array[WatchResponse]
}

///|
impl Transport for MockTransport with fn unary(
  self,
  grpc_method,
  body,
  metadata~,
  timeout?,
) {
  let _ = timeout
  (self.handler)(grpc_method, body, metadata)
}

///|
impl Transport for MockTransport with fn collect(
  self,
  grpc_method,
  body,
  metadata~,
) {
  let _ = (grpc_method, body, metadata)
  self.stream_replies
}

///|
impl Transport for MockTransport with fn watch(self, create, metadata~, group~) {
  let _ = (create, metadata, group)
  FakeWatchStream::{ replies: self.watch_replies, idx: 0, closed: false, }
}

///|
impl Transport for MockTransport with fn keep_alive(self, metadata~, group~) {
  let _ = (self, metadata, group)
  raise refused(12, "not implemented")
}

///|
impl Transport for MockTransport with fn close(self) {
  let _ = self
}

///|
test "txn builder: builds compare, success, failure, and nested ops" {
  let mock = MockTransport::{
    handler: (_, _, _) => @moonetcd.TxnResponse::empty().encode(),
    stream_replies: [],
    watch_replies: [],
  }
  let client = Client::{
    transport: mock,
    config: @moonetcd.default_client_config,
    targets: [],
    token: "",
  }
  let req = client
    .kv()
    .build_txn()
    .when(cmp_value(b"k", @moonetcd.CompareResult::Equal, b"v1"))
    .when(cmp_mod(b"k", @moonetcd.CompareResult::Equal, 5L))
    .when(cmp_create(b"k", @moonetcd.CompareResult::Greater, 0L))
    .when(cmp_version(b"k", @moonetcd.CompareResult::NotEqual, 9L))
    .when(cmp_lease(b"k", @moonetcd.CompareResult::Equal, 7L))
    .then_put(b"k", b"v2", lease=7L, prev_kv=true)
    .then_delete(b"old")
    .then_op(op_txn(@moonetcd.TxnRequest::empty()))
    .else_get(b"k")
    .build()
  assert_eq(req.compare.length(), 5)
  assert_eq(req.success.length(), 3)
  assert_eq(req.failure.length(), 1)
  let decoded = @moonetcd.TxnRequest::decode(req.encode())
  assert_eq(decoded.compare.length(), 5)
  assert_eq(decoded.success.length(), 3)
  assert_eq(decoded.failure.length(), 1)
}

///|
async test "client: transparent re-authentication on UNAUTHENTICATED" {
  let mut range_calls = 0
  let mut auth_calls = 0
  let mock = MockTransport::{
    handler: (m, _, metadata) => {
      if m == "/etcdserverpb.Auth/Authenticate" {
        auth_calls = auth_calls + 1
        @moonetcd.AuthenticateResponse::{
          header: @moonetcd.ResponseHeader::empty(),
          token: "fresh-tok",
        }.encode()
      } else if m == "/etcdserverpb.KV/Range" {
        range_calls = range_calls + 1
        let tok = if metadata.length() > 0 {
          @utf8.decode_lossy(metadata[0].value[:])
        } else {
          ""
        }
        if tok != "fresh-tok" {
          raise refused(16, "etcdserver: invalid auth token")
        }
        @moonetcd.RangeResponse::empty().encode()
      } else {
        raise refused(12, "unexpected: " + m)
      }
    },
    stream_replies: [],
    watch_replies: [],
  }
  let config = @moonetcd.ClientConfig::{
    ..@moonetcd.default_client_config,
    endpoints: ["127.0.0.1:2379"],
    username: "root",
    password: "secret",
    token: "stale-tok",
  }
  let client = Client::{
    transport: mock,
    config,
    targets: [("127.0.0.1", 2379)],
    token: "stale-tok",
  }
  let _ = client.kv().get(b"/a")
  assert_eq(auth_calls, 1)
  assert_eq(range_calls, 2)
  assert_eq(client.token, "fresh-tok")
}

///|
async test "client: sync_endpoints updates targets from MemberList" {
  let mock = MockTransport::{
    handler: (m, _, _) => {
      if m == "/etcdserverpb.Cluster/MemberList" {
        @moonetcd.MemberListResponse::{
          header: @moonetcd.ResponseHeader::empty(),
          members: [
            @moonetcd.Member::{
              id: 1UL,
              name: "m1",
              peer_urls: [],
              client_urls: ["http://10.0.0.1:2379"],
            },
            @moonetcd.Member::{
              id: 2UL,
              name: "m2",
              peer_urls: [],
              client_urls: ["https://10.0.0.2:2380"],
            },
          ],
        }.encode()
      } else {
        raise refused(12, "unexpected")
      }
    },
    stream_replies: [],
    watch_replies: [],
  }
  let client = Client::{
    transport: mock,
    config: @moonetcd.default_client_config,
    targets: [("127.0.0.1", 2379)],
    token: "",
  }
  client.sync_endpoints()
  assert_eq(client.endpoint_count(), 2)
  assert_eq(client.endpoint_at(0), ("10.0.0.1", 2379))
  assert_eq(client.endpoint_at(1), ("10.0.0.2", 2380))
}

///|
async test "watch: reassembles fragmented responses and raises Compacted" {
  let ev1 = @moonetcd.Event::{
    event_type: @moonetcd.EventType::Put,
    kv: @moonetcd.KeyValue::{
      ..@moonetcd.KeyValue::empty(),
      key: b"/a",
      value: b"1",
    },
    prev_kv: @moonetcd.KeyValue::empty(),
  }
  let ev2 = @moonetcd.Event::{
    event_type: @moonetcd.EventType::Put,
    kv: @moonetcd.KeyValue::{
      ..@moonetcd.KeyValue::empty(),
      key: b"/b",
      value: b"2",
    },
    prev_kv: @moonetcd.KeyValue::empty(),
  }
  let replies = [
    @moonetcd.WatchResponse::{
      ..@moonetcd.WatchResponse::empty(),
      header: @moonetcd.ResponseHeader::{
        ..@moonetcd.ResponseHeader::empty(),
        revision: 10L,
      },
      fragment: true,
      events: [ev1],
    },
    @moonetcd.WatchResponse::{
      ..@moonetcd.WatchResponse::empty(),
      header: @moonetcd.ResponseHeader::{
        ..@moonetcd.ResponseHeader::empty(),
        revision: 11L,
      },
      fragment: false,
      events: [ev2],
    },
    @moonetcd.WatchResponse::{
      ..@moonetcd.WatchResponse::empty(),
      compact_revision: 7L,
      canceled: true,
    },
  ]
  let mock = MockTransport::{
    handler: (_, _, _) => b"",
    stream_replies: [],
    watch_replies: replies,
  }
  let client = Client::{
    transport: mock,
    config: @moonetcd.default_client_config,
    targets: [],
    token: "",
  }
  @async.with_task_group(g => {
    let chan = client
      .watch()
      .watch_create(g, @moonetcd.WatchCreateRequest::empty())
    let merged = chan.next().unwrap()
    assert_eq(merged.events.length(), 2)
    assert_eq(merged.fragment, false)
    assert_eq(chan.last_revision(), 11L)
    let mut compacted = 0L
    ignore(chan.next()) catch {
      @moonetcd.EtcdError::Compacted(r) => compacted = r
      e => raise e
    }
    assert_eq(compacted, 7L)
  })
}

///|
async test "maintenance: snapshot_to streams chunks and returns total bytes" {
  let chunks = [
    @moonetcd.SnapshotResponse::{
      header: @moonetcd.ResponseHeader::empty(),
      remaining_bytes: 3L,
      blob: b"ab",
    }.encode(),
    @moonetcd.SnapshotResponse::{
      header: @moonetcd.ResponseHeader::empty(),
      remaining_bytes: 0L,
      blob: b"cde",
    }.encode(),
  ]
  let mock = MockTransport::{
    handler: (_, _, _) => b"",
    stream_replies: chunks,
    watch_replies: [],
  }
  let client = Client::{
    transport: mock,
    config: @moonetcd.default_client_config,
    targets: [],
    token: "",
  }
  let seen : Array[(Int32, Int64)] = []
  let total = client
    .maintenance()
    .snapshot_to((chunk, rem) => {
      seen.push((chunk.length(), rem))
      ()
    })
  assert_eq(total, 5L)
  assert_eq(seen, [(2, 3L), (3, 0L)])
}
