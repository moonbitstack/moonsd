// The KV service (`etcdserverpb`): read, write, delete, a transactional batch, and
// compaction. Field numbers follow etcd's `rpc.proto` so the bytes match a real
// server. `Txn`'s `Compare` and the two `*Op` unions are oneofs, which the generator
// does not cover, so they are modelled as enums with hand-written wire code.

///|
/// Order of a ranged read (`etcdserverpb.RangeRequest.SortOrder`).
#derive(Eq)
pub(all) enum SortOrder {
  None = 0
  Ascend = 1
  Descend = 2
}

///|
pub extend SortOrder with Eq::{not_equal, equal}

///|
pub fn SortOrder::to_int(self : SortOrder) -> Int32 {
  match self {
    None => 0
    Ascend => 1
    Descend => 2
  }
}

///|
pub fn SortOrder::from_int(n : Int32) -> SortOrder {
  if n == 1 {
    Ascend
  } else if n == 2 {
    Descend
  } else {
    None
  }
}

///|
/// What a ranged read orders by (`etcdserverpb.RangeRequest.SortTarget`).
#derive(Eq)
pub(all) enum SortTarget {
  Key = 0
  Version = 1
  Create = 2
  Mod = 3
  Value = 4
}

///|
pub extend SortTarget with Eq::{not_equal, equal}

///|
pub fn SortTarget::to_int(self : SortTarget) -> Int32 {
  match self {
    Key => 0
    Version => 1
    Create => 2
    Mod => 3
    Value => 4
  }
}

///|
pub fn SortTarget::from_int(n : Int32) -> SortTarget {
  if n == 1 {
    Version
  } else if n == 2 {
    Create
  } else if n == 3 {
    Mod
  } else if n == 4 {
    Value
  } else {
    Key
  }
}

///|
/// Per-call metadata etcd returns with every response (`etcdserverpb.ResponseHeader`).
#derive(Eq)
pub(all) struct ResponseHeader {
  cluster_id : UInt64
  member_id : UInt64
  revision : Int64
  raft_term : UInt64
}

///|
pub extend ResponseHeader with Eq::{not_equal, equal}

///|
pub fn ResponseHeader::empty() -> ResponseHeader {
  { cluster_id: 0, member_id: 0, revision: 0, raft_term: 0, }
}

///|
pub fn ResponseHeader::encode(self : ResponseHeader) -> Bytes {
  let w = @proto.Writer::new()
  if self.cluster_id != 0 {
    w.uint64(1, self.cluster_id)
  }
  if self.member_id != 0 {
    w.uint64(2, self.member_id)
  }
  if self.revision != 0 {
    w.int64(3, self.revision)
  }
  if self.raft_term != 0 {
    w.uint64(4, self.raft_term)
  }
  w.to_bytes()
}

///|
pub fn ResponseHeader::decode(
  data : Bytes,
) -> ResponseHeader raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut cluster_id = 0UL
  let mut member_id = 0UL
  let mut revision = 0L
  let mut raft_term = 0UL
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => cluster_id = r.read_uint64()
      (2, Varint) => member_id = r.read_uint64()
      (3, Varint) => revision = r.read_int64()
      (4, Varint) => raft_term = r.read_uint64()
      (_, wire) => r.skip(wire)
    }
  }
  { cluster_id, member_id, revision, raft_term, }
}

///|
/// A read over `[key, range_end)` (empty `range_end` is a single key), optionally
/// bounded, ordered, and pinned to a revision (`etcdserverpb.RangeRequest`).
#derive(Eq)
pub(all) struct RangeRequest {
  key : Bytes
  range_end : Bytes
  limit : Int64
  revision : Int64
  sort_order : SortOrder
  sort_target : SortTarget
  serializable : Bool
  keys_only : Bool
  count_only : Bool
  min_mod_revision : Int64
  max_mod_revision : Int64
  min_create_revision : Int64
  max_create_revision : Int64
}

///|
pub extend RangeRequest with Eq::{not_equal, equal}

///|
pub fn RangeRequest::empty() -> RangeRequest {
  {
    key: b"",
    range_end: b"",
    limit: 0,
    revision: 0,
    sort_order: None,
    sort_target: Key,
    serializable: false,
    keys_only: false,
    count_only: false,
    min_mod_revision: 0,
    max_mod_revision: 0,
    min_create_revision: 0,
    max_create_revision: 0,
  }
}

///|
pub fn RangeRequest::encode(self : RangeRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.key.length() > 0 {
    w.bytes_(1, self.key)
  }
  if self.range_end.length() > 0 {
    w.bytes_(2, self.range_end)
  }
  if self.limit != 0 {
    w.int64(3, self.limit)
  }
  if self.revision != 0 {
    w.int64(4, self.revision)
  }
  if self.sort_order.to_int() != 0 {
    w.enum_(5, self.sort_order.to_int())
  }
  if self.sort_target.to_int() != 0 {
    w.enum_(6, self.sort_target.to_int())
  }
  if self.serializable {
    w.bool_(7, self.serializable)
  }
  if self.keys_only {
    w.bool_(8, self.keys_only)
  }
  if self.count_only {
    w.bool_(9, self.count_only)
  }
  if self.min_mod_revision != 0 {
    w.int64(10, self.min_mod_revision)
  }
  if self.max_mod_revision != 0 {
    w.int64(11, self.max_mod_revision)
  }
  if self.min_create_revision != 0 {
    w.int64(12, self.min_create_revision)
  }
  if self.max_create_revision != 0 {
    w.int64(13, self.max_create_revision)
  }
  w.to_bytes()
}

///|
pub fn RangeRequest::decode(data : Bytes) -> RangeRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = RangeRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, key: r.read_bytes(), }
      (2, LengthDelimited) => req = { ..req, range_end: r.read_bytes(), }
      (3, Varint) => req = { ..req, limit: r.read_int64(), }
      (4, Varint) => req = { ..req, revision: r.read_int64(), }
      (5, Varint) =>
        req = { ..req, sort_order: SortOrder::from_int(r.read_int32()), }
      (6, Varint) =>
        req = { ..req, sort_target: SortTarget::from_int(r.read_int32()), }
      (7, Varint) => req = { ..req, serializable: r.read_bool(), }
      (8, Varint) => req = { ..req, keys_only: r.read_bool(), }
      (9, Varint) => req = { ..req, count_only: r.read_bool(), }
      (10, Varint) => req = { ..req, min_mod_revision: r.read_int64(), }
      (11, Varint) => req = { ..req, max_mod_revision: r.read_int64(), }
      (12, Varint) => req = { ..req, min_create_revision: r.read_int64(), }
      (13, Varint) => req = { ..req, max_create_revision: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
/// The result of a `Range` (`etcdserverpb.RangeResponse`): the matched key/values,
/// whether more remain beyond `limit`, and the total count in the range.
#derive(Eq)
pub(all) struct RangeResponse {
  header : ResponseHeader
  kvs : Array[KeyValue]
  more : Bool
  count : Int64
}

///|
pub extend RangeResponse with Eq::{not_equal, equal}

///|
pub fn RangeResponse::empty() -> RangeResponse {
  { header: ResponseHeader::empty(), kvs: [], more: false, count: 0, }
}

///|
pub fn RangeResponse::encode(self : RangeResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for kv in self.kvs {
    w.message_(2, kv.encode())
  }
  if self.more {
    w.bool_(3, self.more)
  }
  if self.count != 0 {
    w.int64(4, self.count)
  }
  w.to_bytes()
}

///|
pub fn RangeResponse::decode(
  data : Bytes,
) -> RangeResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  let kvs : Array[KeyValue] = []
  let mut more = false
  let mut count = 0L
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (2, LengthDelimited) => kvs.push(KeyValue::decode(r.read_bytes()))
      (3, Varint) => more = r.read_bool()
      (4, Varint) => count = r.read_int64()
      (_, wire) => r.skip(wire)
    }
  }
  { header, kvs, more, count, }
}
