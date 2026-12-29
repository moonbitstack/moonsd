// Compare, RequestOp, ResponseOp, and Txn messages (etcdserverpb.KV).

///|
/// The comparison kind in a `Txn` (`etcdserverpb.Compare.CompareResult`).
#derive(Eq)
pub(all) enum CompareResult {
  Equal = 0
  Greater = 1
  Less = 2
  NotEqual = 3
}

///|
pub extend CompareResult with Eq::{not_equal, equal}

///|
pub fn CompareResult::to_int(self : CompareResult) -> Int32 {
  match self {
    Equal => 0
    Greater => 1
    Less => 2
    NotEqual => 3
  }
}

///|
pub fn CompareResult::from_int(n : Int32) -> CompareResult {
  if n == 1 {
    Greater
  } else if n == 2 {
    Less
  } else if n == 3 {
    NotEqual
  } else {
    Equal
  }
}

///|
/// What a `Txn` compares (`etcdserverpb.Compare.CompareTarget`).
#derive(Eq)
pub(all) enum CompareTarget {
  Version = 0
  Create = 1
  Mod = 2
  Value = 3
  Lease = 4
}

///|
pub extend CompareTarget with Eq::{not_equal, equal}

///|
pub fn CompareTarget::to_int(self : CompareTarget) -> Int32 {
  match self {
    Version => 0
    Create => 1
    Mod => 2
    Value => 3
    Lease => 4
  }
}

///|
pub fn CompareTarget::from_int(n : Int32) -> CompareTarget {
  if n == 1 {
    Create
  } else if n == 2 {
    Mod
  } else if n == 3 {
    Value
  } else if n == 4 {
    Lease
  } else {
    Version
  }
}

///|
/// The value a `Compare` tests, the oneof `target_union` of `etcdserverpb.Compare`.
#derive(Eq)
pub(all) enum CmpTarget {
  Version(Int64)
  CreateRevision(Int64)
  ModRevision(Int64)
  Value(Bytes)
  Lease(Int64)
}

///|
pub extend CmpTarget with Eq::{not_equal, equal}

///|
/// One guarded test in a `Txn` (`etcdserverpb.Compare`): compare `target` of `key`
/// (or `[key, range_end)`) against `target_union` with `result`.
#derive(Eq)
pub(all) struct Compare {
  result : CompareResult
  target : CompareTarget
  key : Bytes
  range_end : Bytes
  target_union : CmpTarget
}

///|
pub extend Compare with Eq::{not_equal, equal}

///|
pub fn Compare::empty() -> Compare {
  {
    result: Equal,
    target: Version,
    key: b"",
    range_end: b"",
    target_union: Version(0),
  }
}

///|
pub fn Compare::encode(self : Compare) -> Bytes {
  let w = @proto.Writer::new()
  w.enum_(1, self.result.to_int())
  w.enum_(2, self.target.to_int())
  if self.key.length() > 0 {
    w.bytes_(3, self.key)
  }
  if self.range_end.length() > 0 {
    w.bytes_(64, self.range_end)
  }
  match self.target_union {
    Version(v) => w.int64(4, v)
    CreateRevision(v) => w.int64(5, v)
    ModRevision(v) => w.int64(6, v)
    Value(v) => w.bytes_(7, v)
    Lease(v) => w.int64(8, v)
  }
  w.to_bytes()
}

///|
pub fn Compare::decode(data : Bytes) -> Compare raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut cmp = Compare::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) =>
        cmp = { ..cmp, result: CompareResult::from_int(r.read_int32()), }
      (2, Varint) =>
        cmp = { ..cmp, target: CompareTarget::from_int(r.read_int32()), }
      (3, LengthDelimited) => cmp = { ..cmp, key: r.read_bytes(), }
      (4, Varint) => cmp = { ..cmp, target_union: Version(r.read_int64()), }
      (5, Varint) =>
        cmp = { ..cmp, target_union: CreateRevision(r.read_int64()), }
      (6, Varint) => cmp = { ..cmp, target_union: ModRevision(r.read_int64()), }
      (7, LengthDelimited) =>
        cmp = { ..cmp, target_union: Value(r.read_bytes()), }
      (8, Varint) => cmp = { ..cmp, target_union: Lease(r.read_int64()), }
      (64, LengthDelimited) => cmp = { ..cmp, range_end: r.read_bytes(), }
      (_, wire) => r.skip(wire)
    }
  }
  cmp
}

///|
/// A step of a `Txn`, the oneof `request_union` of `etcdserverpb.TxnRequest`.
#derive(Eq)
pub(all) enum RequestOp {
  RequestRange(RangeRequest)
  RequestPut(PutRequest)
  RequestDeleteRange(DeleteRangeRequest)
  RequestTxn(TxnRequest)
}

///|
pub extend RequestOp with Eq::{not_equal, equal}

///|
pub fn RequestOp::encode(self : RequestOp) -> Bytes {
  let w = @proto.Writer::new()
  match self {
    RequestRange(x) => w.message_(1, x.encode())
    RequestPut(x) => w.message_(2, x.encode())
    RequestDeleteRange(x) => w.message_(3, x.encode())
    RequestTxn(x) => w.message_(4, x.encode())
  }
  w.to_bytes()
}

///|
pub fn RequestOp::decode(data : Bytes) -> RequestOp raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut result : RequestOp = RequestRange(RangeRequest::empty())
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        result = RequestRange(RangeRequest::decode(r.read_bytes()))
      (2, LengthDelimited) =>
        result = RequestPut(PutRequest::decode(r.read_bytes()))
      (3, LengthDelimited) =>
        result = RequestDeleteRange(DeleteRangeRequest::decode(r.read_bytes()))
      (4, LengthDelimited) =>
        result = RequestTxn(TxnRequest::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  result
}

///|
/// The outcome of a `Txn` step, the oneof `response_union` of
/// `etcdserverpb.TxnResponse`.
#derive(Eq)
pub(all) enum ResponseOp {
  ResponseRange(RangeResponse)
  ResponsePut(PutResponse)
  ResponseDeleteRange(DeleteRangeResponse)
  ResponseTxn(TxnResponse)
}

///|
pub extend ResponseOp with Eq::{not_equal, equal}

///|
pub fn ResponseOp::encode(self : ResponseOp) -> Bytes {
  let w = @proto.Writer::new()
  match self {
    ResponseRange(x) => w.message_(1, x.encode())
    ResponsePut(x) => w.message_(2, x.encode())
    ResponseDeleteRange(x) => w.message_(3, x.encode())
    ResponseTxn(x) => w.message_(4, x.encode())
  }
  w.to_bytes()
}

///|
pub fn ResponseOp::decode(data : Bytes) -> ResponseOp raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut result : ResponseOp = ResponseRange(RangeResponse::empty())
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        result = ResponseRange(RangeResponse::decode(r.read_bytes()))
      (2, LengthDelimited) =>
        result = ResponsePut(PutResponse::decode(r.read_bytes()))
      (3, LengthDelimited) =>
        result = ResponseDeleteRange(
          DeleteRangeResponse::decode(r.read_bytes()),
        )
      (4, LengthDelimited) =>
        result = ResponseTxn(TxnResponse::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  result
}

///|
/// A conditional batch (`etcdserverpb.TxnRequest`): when every `compare` holds, the
/// `success` ops run; otherwise the `failure` ops run.
#derive(Eq)
pub(all) struct TxnRequest {
  compare : Array[Compare]
  success : Array[RequestOp]
  failure : Array[RequestOp]
}

///|
pub extend TxnRequest with Eq::{not_equal, equal}

///|
pub fn TxnRequest::empty() -> TxnRequest {
  { compare: [], success: [], failure: [], }
}

///|
pub fn TxnRequest::encode(self : TxnRequest) -> Bytes {
  let w = @proto.Writer::new()
  for c in self.compare {
    w.message_(1, c.encode())
  }
  for op in self.success {
    w.message_(2, op.encode())
  }
  for op in self.failure {
    w.message_(3, op.encode())
  }
  w.to_bytes()
}

///|
pub fn TxnRequest::decode(data : Bytes) -> TxnRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let compare : Array[Compare] = []
  let success : Array[RequestOp] = []
  let failure : Array[RequestOp] = []
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => compare.push(Compare::decode(r.read_bytes()))
      (2, LengthDelimited) => success.push(RequestOp::decode(r.read_bytes()))
      (3, LengthDelimited) => failure.push(RequestOp::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  { compare, success, failure, }
}

///|
pub fn TxnResponse::empty() -> TxnResponse {
  { header: ResponseHeader::empty(), succeeded: false, responses: [], }
}

///|
/// The result of a `Txn` (`etcdserverpb.TxnResponse`).
#derive(Eq)
pub(all) struct TxnResponse {
  header : ResponseHeader
  succeeded : Bool
  responses : Array[ResponseOp]
}

///|
pub extend TxnResponse with Eq::{not_equal, equal}

///|
pub fn TxnResponse::encode(self : TxnResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.succeeded {
    w.bool_(2, self.succeeded)
  }
  for op in self.responses {
    w.message_(3, op.encode())
  }
  w.to_bytes()
}

///|
pub fn TxnResponse::decode(data : Bytes) -> TxnResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  let mut succeeded = false
  let responses : Array[ResponseOp] = []
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (2, Varint) => succeeded = r.read_bool()
      (3, LengthDelimited) => responses.push(ResponseOp::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  { header, succeeded, responses, }
}
