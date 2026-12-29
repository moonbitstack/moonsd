// The Lease service (`etcdserverpb`): grant, revoke, renew (keep alive), inspect, and
// list. Field numbers follow etcd's `lease.proto`.

///|
/// Ask etcd for a lease living `ttl` seconds, with a caller-chosen `id`
/// (`etcdserverpb.LeaseGrantRequest`). `id` 0 lets the server assign one.
#derive(Eq)
pub(all) struct LeaseGrantRequest {
  ttl : Int64
  id : Int64
}

///|
pub extend LeaseGrantRequest with Eq::{not_equal, equal}

///|
pub fn LeaseGrantRequest::empty() -> LeaseGrantRequest {
  { ttl: 0, id: 0, }
}

///|
pub fn LeaseGrantRequest::encode(self : LeaseGrantRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.ttl != 0 {
    w.int64(1, self.ttl)
  }
  if self.id != 0 {
    w.int64(2, self.id)
  }
  w.to_bytes()
}

///|
pub fn LeaseGrantRequest::decode(
  data : Bytes,
) -> LeaseGrantRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = LeaseGrantRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { ..req, ttl: r.read_int64(), }
      (2, Varint) => req = { ..req, id: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn LeaseGrantResponse::empty() -> LeaseGrantResponse {
  { header: ResponseHeader::empty(), id: 0, ttl: 0, error: "", }
}

///|
/// The granted lease (`etcdserverpb.LeaseGrantResponse`). `error` is non-empty when
/// the grant failed.
#derive(Eq)
pub(all) struct LeaseGrantResponse {
  header : ResponseHeader
  id : Int64
  ttl : Int64
  error : String
}

///|
pub extend LeaseGrantResponse with Eq::{not_equal, equal}

///|
pub fn LeaseGrantResponse::encode(self : LeaseGrantResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.id != 0 {
    w.int64(2, self.id)
  }
  if self.ttl != 0 {
    w.int64(3, self.ttl)
  }
  if self.error.length() > 0 {
    w.string_(4, self.error)
  }
  w.to_bytes()
}

///|
pub fn LeaseGrantResponse::decode(
  data : Bytes,
) -> LeaseGrantResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = LeaseGrantResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, id: r.read_int64(), }
      (3, Varint) => resp = { ..resp, ttl: r.read_int64(), }
      (4, LengthDelimited) => resp = { ..resp, error: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Revoke lease `id` (`etcdserverpb.LeaseRevokeRequest`).
#derive(Eq)
pub(all) struct LeaseRevokeRequest {
  id : Int64
}

///|
pub extend LeaseRevokeRequest with Eq::{not_equal, equal}

///|
pub fn LeaseRevokeRequest::empty() -> LeaseRevokeRequest {
  { id: 0, }
}

///|
pub fn LeaseRevokeRequest::encode(self : LeaseRevokeRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.id != 0 {
    w.int64(1, self.id)
  }
  w.to_bytes()
}

///|
pub fn LeaseRevokeRequest::decode(
  data : Bytes,
) -> LeaseRevokeRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = LeaseRevokeRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { id: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn LeaseRevokeResponse::empty() -> LeaseRevokeResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// The result of a revoke (`etcdserverpb.LeaseRevokeResponse`).
#derive(Eq)
pub(all) struct LeaseRevokeResponse {
  header : ResponseHeader
}

///|
pub extend LeaseRevokeResponse with Eq::{not_equal, equal}

///|
pub fn LeaseRevokeResponse::encode(self : LeaseRevokeResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn LeaseRevokeResponse::decode(
  data : Bytes,
) -> LeaseRevokeResponse raise @proto.Refused {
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
/// Renew lease `id` (`etcdserverpb.LeaseKeepAliveRequest`).
#derive(Eq)
pub(all) struct LeaseKeepAliveRequest {
  id : Int64
}

///|
pub extend LeaseKeepAliveRequest with Eq::{not_equal, equal}

///|
pub fn LeaseKeepAliveRequest::empty() -> LeaseKeepAliveRequest {
  { id: 0, }
}

///|
pub fn LeaseKeepAliveRequest::encode(self : LeaseKeepAliveRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.id != 0 {
    w.int64(1, self.id)
  }
  w.to_bytes()
}

///|
pub fn LeaseKeepAliveRequest::decode(
  data : Bytes,
) -> LeaseKeepAliveRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = LeaseKeepAliveRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { id: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn LeaseKeepAliveResponse::empty() -> LeaseKeepAliveResponse {
  { header: ResponseHeader::empty(), id: 0, ttl: 0, }
}

///|
/// The renewed lease and its remaining `ttl` (`etcdserverpb.LeaseKeepAliveResponse`).
/// A `ttl` of 0 means the lease has expired.
#derive(Eq)
pub(all) struct LeaseKeepAliveResponse {
  header : ResponseHeader
  id : Int64
  ttl : Int64
}

///|
pub extend LeaseKeepAliveResponse with Eq::{not_equal, equal}

///|
pub fn LeaseKeepAliveResponse::encode(self : LeaseKeepAliveResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.id != 0 {
    w.int64(2, self.id)
  }
  if self.ttl != 0 {
    w.int64(3, self.ttl)
  }
  w.to_bytes()
}

///|
pub fn LeaseKeepAliveResponse::decode(
  data : Bytes,
) -> LeaseKeepAliveResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = LeaseKeepAliveResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, id: r.read_int64(), }
      (3, Varint) => resp = { ..resp, ttl: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}
