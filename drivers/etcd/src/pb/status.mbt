// Snapshot, Hash, HashKV, Defragment, Status, and MoveLeader messages.

///|
/// Snapshot of cluster state (`etcdserverpb.SnapshotRequest`).
#derive(Eq)
pub(all) struct SnapshotRequest {}

///|
pub extend SnapshotRequest with Eq::{not_equal, equal}

///|
pub fn SnapshotRequest::encode(self : SnapshotRequest) -> Bytes {
  let _ = self
  let w = @proto.Writer::new()
  w.to_bytes()
}

///|
pub fn SnapshotRequest::decode(data : Bytes) -> SnapshotRequest {
  let _ = data
  SnapshotRequest::{ }
}

///|
pub fn SnapshotResponse::empty() -> SnapshotResponse {
  { header: ResponseHeader::empty(), blob: b"", remaining_bytes: 0, }
}

///|
/// One chunk of a snapshot stream (`etcdserverpb.SnapshotResponse`).
#derive(Eq)
pub(all) struct SnapshotResponse {
  header : ResponseHeader
  blob : Bytes
  remaining_bytes : Int64
}

///|
pub extend SnapshotResponse with Eq::{not_equal, equal}

///|
pub fn SnapshotResponse::encode(self : SnapshotResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.blob.length() > 0 {
    w.bytes_(3, self.blob)
  }
  if self.remaining_bytes != 0 {
    w.int64(2, self.remaining_bytes)
  }
  w.to_bytes()
}

///|
pub fn SnapshotResponse::decode(
  data : Bytes,
) -> SnapshotResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = SnapshotResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (3, LengthDelimited) => resp = { ..resp, blob: r.read_bytes(), }
      (2, Varint) => resp = { ..resp, remaining_bytes: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// A hash of the backend (`etcdserverpb.HashResponse`); `HashKV` pins a revision.
#derive(Eq)
pub(all) struct HashResponse {
  header : ResponseHeader
  hash : UInt32
}

///|
pub extend HashResponse with Eq::{not_equal, equal}

///|
pub fn HashResponse::empty() -> HashResponse {
  { header: ResponseHeader::empty(), hash: 0, }
}

///|
pub fn HashResponse::encode(self : HashResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.hash != 0 {
    w.uint32(2, self.hash)
  }
  w.to_bytes()
}

///|
pub fn HashResponse::decode(data : Bytes) -> HashResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = HashResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, hash: r.read_uint32(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
pub fn HashKVResponse::empty() -> HashKVResponse {
  {
    header: ResponseHeader::empty(),
    hash: 0,
    compact_revision: 0,
    hash_revision: 0,
  }
}

///|
/// A hash of the backend at a pinned revision (`etcdserverpb.HashKVResponse`).
#derive(Eq)
pub(all) struct HashKVResponse {
  header : ResponseHeader
  hash : UInt32
  compact_revision : Int64
  hash_revision : Int64
}

///|
pub extend HashKVResponse with Eq::{not_equal, equal}

///|
pub fn HashKVResponse::encode(self : HashKVResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.hash != 0 {
    w.uint32(2, self.hash)
  }
  if self.compact_revision != 0 {
    w.int64(3, self.compact_revision)
  }
  if self.hash_revision != 0 {
    w.int64(4, self.hash_revision)
  }
  w.to_bytes()
}

///|
pub fn HashKVResponse::decode(
  data : Bytes,
) -> HashKVResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = HashKVResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, hash: r.read_uint32(), }
      (3, Varint) => resp = { ..resp, compact_revision: r.read_int64(), }
      (4, Varint) => resp = { ..resp, hash_revision: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
pub fn DefragmentResponse::empty() -> DefragmentResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// The reply to a `Defragment` (`etcdserverpb.DefragmentResponse`).
#derive(Eq)
pub(all) struct DefragmentResponse {
  header : ResponseHeader
}

///|
pub extend DefragmentResponse with Eq::{not_equal, equal}

///|
pub fn DefragmentResponse::encode(self : DefragmentResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn DefragmentResponse::decode(
  data : Bytes,
) -> DefragmentResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (_, wire) => r.skip(wire)
    }
  }
  { header, }
}

///|
/// Cluster status (`etcdserverpb.StatusResponse`).
#derive(Eq)
pub(all) struct StatusResponse {
  header : ResponseHeader
  version : String
  db_size : Int64
  leader : UInt64
  raft_index : UInt64
  raft_term : UInt64
  raft_applied_index : UInt64
  errors : Array[Alarm]
  db_size_in_use : Int64
}

///|
pub extend StatusResponse with Eq::{not_equal, equal}

///|
pub fn StatusResponse::empty() -> StatusResponse {
  {
    header: ResponseHeader::empty(),
    version: "",
    db_size: 0,
    leader: 0,
    raft_index: 0,
    raft_term: 0,
    raft_applied_index: 0,
    errors: [],
    db_size_in_use: 0,
  }
}

///|
pub fn StatusResponse::encode(self : StatusResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.version.length() > 0 {
    w.string_(2, self.version)
  }
  if self.db_size != 0 {
    w.int64(3, self.db_size)
  }
  if self.leader != 0 {
    w.uint64(4, self.leader)
  }
  if self.raft_index != 0 {
    w.uint64(5, self.raft_index)
  }
  if self.raft_term != 0 {
    w.uint64(6, self.raft_term)
  }
  if self.raft_applied_index != 0 {
    w.uint64(7, self.raft_applied_index)
  }
  for e in self.errors {
    w.message_(8, e.encode())
  }
  if self.db_size_in_use != 0 {
    w.int64(9, self.db_size_in_use)
  }
  w.to_bytes()
}

///|
pub fn StatusResponse::decode(
  data : Bytes,
) -> StatusResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = StatusResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp = { ..resp, version: r.read_string(), }
      (3, Varint) => resp = { ..resp, db_size: r.read_int64(), }
      (4, Varint) => resp = { ..resp, leader: r.read_uint64(), }
      (5, Varint) => resp = { ..resp, raft_index: r.read_uint64(), }
      (6, Varint) => resp = { ..resp, raft_term: r.read_uint64(), }
      (7, Varint) => resp = { ..resp, raft_applied_index: r.read_uint64(), }
      (8, LengthDelimited) => resp.errors.push(Alarm::decode(r.read_bytes()))
      (9, Varint) => resp = { ..resp, db_size_in_use: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Move leadership to `target_id` (`etcdserverpb.MoveLeaderRequest`).
#derive(Eq)
pub(all) struct MoveLeaderRequest {
  target_id : UInt64
}

///|
pub extend MoveLeaderRequest with Eq::{not_equal, equal}

///|
pub fn MoveLeaderRequest::empty() -> MoveLeaderRequest {
  { target_id: 0, }
}

///|
pub fn MoveLeaderRequest::encode(self : MoveLeaderRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.target_id != 0 {
    w.uint64(1, self.target_id)
  }
  w.to_bytes()
}

///|
pub fn MoveLeaderRequest::decode(
  data : Bytes,
) -> MoveLeaderRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = MoveLeaderRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { target_id: r.read_uint64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn MoveLeaderResponse::empty() -> MoveLeaderResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Move-leadership reply (`etcdserverpb.MoveLeaderResponse`).
#derive(Eq)
pub(all) struct MoveLeaderResponse {
  header : ResponseHeader
}

///|
pub extend MoveLeaderResponse with Eq::{not_equal, equal}

///|
pub fn MoveLeaderResponse::encode(self : MoveLeaderResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn MoveLeaderResponse::decode(
  data : Bytes,
) -> MoveLeaderResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (_, wire) => r.skip(wire)
    }
  }
  { header, }
}
