// Put, DeleteRange, and Compaction messages (etcdserverpb.KV).

///|
/// A write of `value` at `key`, optionally under `lease` (`etcdserverpb.PutRequest`).
#derive(Eq)
pub(all) struct PutRequest {
  key : Bytes
  value : Bytes
  lease : Int64
  prev_kv : Bool
  ignore_value : Bool
  ignore_lease : Bool
}

///|
pub extend PutRequest with Eq::{not_equal, equal}

///|
pub fn PutRequest::empty() -> PutRequest {
  {
    key: b"",
    value: b"",
    lease: 0,
    prev_kv: false,
    ignore_value: false,
    ignore_lease: false,
  }
}

///|
pub fn PutRequest::encode(self : PutRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.key.length() > 0 {
    w.bytes_(1, self.key)
  }
  if self.value.length() > 0 {
    w.bytes_(2, self.value)
  }
  if self.lease != 0 {
    w.int64(3, self.lease)
  }
  if self.prev_kv {
    w.bool_(4, self.prev_kv)
  }
  if self.ignore_value {
    w.bool_(5, self.ignore_value)
  }
  if self.ignore_lease {
    w.bool_(6, self.ignore_lease)
  }
  w.to_bytes()
}

///|
pub fn PutRequest::decode(data : Bytes) -> PutRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = PutRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, key: r.read_bytes(), }
      (2, LengthDelimited) => req = { ..req, value: r.read_bytes(), }
      (3, Varint) => req = { ..req, lease: r.read_int64(), }
      (4, Varint) => req = { ..req, prev_kv: r.read_bool(), }
      (5, Varint) => req = { ..req, ignore_value: r.read_bool(), }
      (6, Varint) => req = { ..req, ignore_lease: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn PutResponse::empty() -> PutResponse {
  { header: ResponseHeader::empty(), prev_kv: KeyValue::empty(), }
}

///|
/// The previous key/value a `Put` replaced, when `prev_kv` was set
/// (`etcdserverpb.PutResponse`).
#derive(Eq)
pub(all) struct PutResponse {
  header : ResponseHeader
  prev_kv : KeyValue
}

///|
pub extend PutResponse with Eq::{not_equal, equal}

///|
pub fn PutResponse::encode(self : PutResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if !self.prev_kv.is_empty() {
    w.message_(2, self.prev_kv.encode())
  }
  w.to_bytes()
}

///|
pub fn PutResponse::decode(data : Bytes) -> PutResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  let mut prev_kv = KeyValue::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (2, LengthDelimited) => prev_kv = KeyValue::decode(r.read_bytes())
      (_, wire) => r.skip(wire)
    }
  }
  { header, prev_kv, }
}

///|
/// A delete over `[key, range_end)` (`etcdserverpb.DeleteRangeRequest`).
#derive(Eq)
pub(all) struct DeleteRangeRequest {
  key : Bytes
  range_end : Bytes
  prev_kv : Bool
}

///|
pub extend DeleteRangeRequest with Eq::{not_equal, equal}

///|
pub fn DeleteRangeRequest::empty() -> DeleteRangeRequest {
  { key: b"", range_end: b"", prev_kv: false, }
}

///|
pub fn DeleteRangeRequest::encode(self : DeleteRangeRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.key.length() > 0 {
    w.bytes_(1, self.key)
  }
  if self.range_end.length() > 0 {
    w.bytes_(2, self.range_end)
  }
  if self.prev_kv {
    w.bool_(3, self.prev_kv)
  }
  w.to_bytes()
}

///|
pub fn DeleteRangeRequest::decode(
  data : Bytes,
) -> DeleteRangeRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = DeleteRangeRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, key: r.read_bytes(), }
      (2, LengthDelimited) => req = { ..req, range_end: r.read_bytes(), }
      (3, Varint) => req = { ..req, prev_kv: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn DeleteRangeResponse::empty() -> DeleteRangeResponse {
  { header: ResponseHeader::empty(), deleted: 0, prev_kvs: [], }
}

///|
/// The count removed and, when `prev_kv` was set, the key/values that were
/// (`etcdserverpb.DeleteRangeResponse`).
#derive(Eq)
pub(all) struct DeleteRangeResponse {
  header : ResponseHeader
  deleted : Int64
  prev_kvs : Array[KeyValue]
}

///|
pub extend DeleteRangeResponse with Eq::{not_equal, equal}

///|
pub fn DeleteRangeResponse::encode(self : DeleteRangeResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.deleted != 0 {
    w.int64(2, self.deleted)
  }
  for kv in self.prev_kvs {
    w.message_(3, kv.encode())
  }
  w.to_bytes()
}

///|
pub fn DeleteRangeResponse::decode(
  data : Bytes,
) -> DeleteRangeResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  let mut deleted = 0L
  let prev_kvs : Array[KeyValue] = []
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (2, Varint) => deleted = r.read_int64()
      (3, LengthDelimited) => prev_kvs.push(KeyValue::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  { header, deleted, prev_kvs, }
}

///|
/// A request to discard history before `revision` (`etcdserverpb.CompactionRequest`).
#derive(Eq)
pub(all) struct CompactionRequest {
  revision : Int64
  physical : Bool
}

///|
pub extend CompactionRequest with Eq::{not_equal, equal}

///|
pub fn CompactionRequest::empty() -> CompactionRequest {
  { revision: 0, physical: false, }
}

///|
pub fn CompactionRequest::encode(self : CompactionRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.revision != 0 {
    w.int64(1, self.revision)
  }
  if self.physical {
    w.bool_(2, self.physical)
  }
  w.to_bytes()
}

///|
pub fn CompactionRequest::decode(
  data : Bytes,
) -> CompactionRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = CompactionRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { ..req, revision: r.read_int64(), }
      (2, Varint) => req = { ..req, physical: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn CompactionResponse::empty() -> CompactionResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// The result of a compaction (`etcdserverpb.CompactionResponse`).
#derive(Eq)
pub(all) struct CompactionResponse {
  header : ResponseHeader
}

///|
pub extend CompactionResponse with Eq::{not_equal, equal}

///|
pub fn CompactionResponse::encode(self : CompactionResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn CompactionResponse::decode(
  data : Bytes,
) -> CompactionResponse raise @proto.Refused {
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
