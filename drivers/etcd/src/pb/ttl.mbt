// LeaseTimeToLive, LeaseStatus, and LeaseLeases messages (etcdserverpb.Lease).

///|
/// Inspect lease `id`, optionally listing the keys attached to it
/// (`etcdserverpb.LeaseTimeToLiveRequest`).
#derive(Eq)
pub(all) struct LeaseTimeToLiveRequest {
  id : Int64
  keys : Bool
}

///|
pub extend LeaseTimeToLiveRequest with Eq::{not_equal, equal}

///|
pub fn LeaseTimeToLiveRequest::empty() -> LeaseTimeToLiveRequest {
  { id: 0, keys: false, }
}

///|
pub fn LeaseTimeToLiveRequest::encode(self : LeaseTimeToLiveRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.id != 0 {
    w.int64(1, self.id)
  }
  if self.keys {
    w.bool_(2, self.keys)
  }
  w.to_bytes()
}

///|
pub fn LeaseTimeToLiveRequest::decode(
  data : Bytes,
) -> LeaseTimeToLiveRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = LeaseTimeToLiveRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { ..req, id: r.read_int64(), }
      (2, Varint) => req = { ..req, keys: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn LeaseTimeToLiveResponse::empty() -> LeaseTimeToLiveResponse {
  { header: ResponseHeader::empty(), id: 0, ttl: 0, granted_ttl: 0, keys: [], }
}

///|
/// A lease's remaining time (`etcdserverpb.LeaseTimeToLiveResponse`).
#derive(Eq)
pub(all) struct LeaseTimeToLiveResponse {
  header : ResponseHeader
  id : Int64
  ttl : Int64
  granted_ttl : Int64
  keys : Array[Bytes]
}

///|
pub extend LeaseTimeToLiveResponse with Eq::{not_equal, equal}

///|
pub fn LeaseTimeToLiveResponse::encode(self : LeaseTimeToLiveResponse) -> Bytes {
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
  if self.granted_ttl != 0 {
    w.int64(4, self.granted_ttl)
  }
  for k in self.keys {
    w.bytes_(5, k)
  }
  w.to_bytes()
}

///|
pub fn LeaseTimeToLiveResponse::decode(
  data : Bytes,
) -> LeaseTimeToLiveResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = LeaseTimeToLiveResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, id: r.read_int64(), }
      (3, Varint) => resp = { ..resp, ttl: r.read_int64(), }
      (4, Varint) => resp = { ..resp, granted_ttl: r.read_int64(), }
      (5, LengthDelimited) => resp.keys.push(r.read_bytes())
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// One lease's id (`etcdserverpb.LeaseStatus`).
#derive(Eq)
pub(all) struct LeaseStatus {
  id : Int64
}

///|
pub extend LeaseStatus with Eq::{not_equal, equal}

///|
pub fn LeaseStatus::empty() -> LeaseStatus {
  { id: 0, }
}

///|
pub fn LeaseStatus::encode(self : LeaseStatus) -> Bytes {
  let w = @proto.Writer::new()
  if self.id != 0 {
    w.int64(1, self.id)
  }
  w.to_bytes()
}

///|
pub fn LeaseStatus::decode(data : Bytes) -> LeaseStatus raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut s = LeaseStatus::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => s = { id: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  s
}

///|
pub fn LeaseLeasesResponse::empty() -> LeaseLeasesResponse {
  { header: ResponseHeader::empty(), leases: [], }
}

///|
/// The list of leases (`etcdserverpb.LeaseLeasesResponse`).
#derive(Eq)
pub(all) struct LeaseLeasesResponse {
  header : ResponseHeader
  leases : Array[LeaseStatus]
}

///|
pub extend LeaseLeasesResponse with Eq::{not_equal, equal}

///|
pub fn LeaseLeasesResponse::encode(self : LeaseLeasesResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for l in self.leases {
    w.message_(2, l.encode())
  }
  w.to_bytes()
}

///|
pub fn LeaseLeasesResponse::decode(
  data : Bytes,
) -> LeaseLeasesResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = LeaseLeasesResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) =>
        resp.leases.push(LeaseStatus::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  resp
}
