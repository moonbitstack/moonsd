// MemberList and MemberPromote messages (etcdserverpb.Cluster).

///|
/// List the cluster members (`etcdserverpb.MemberListRequest`).
#derive(Eq)
pub(all) struct MemberListRequest {
  linearizable : Bool
}

///|
pub extend MemberListRequest with Eq::{not_equal, equal}

///|
pub fn MemberListRequest::empty() -> MemberListRequest {
  { linearizable: false, }
}

///|
pub fn MemberListRequest::encode(self : MemberListRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.linearizable {
    w.bool_(1, self.linearizable)
  }
  w.to_bytes()
}

///|
pub fn MemberListRequest::decode(
  data : Bytes,
) -> MemberListRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = MemberListRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { linearizable: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn MemberListResponse::empty() -> MemberListResponse {
  { header: ResponseHeader::empty(), members: [], }
}

///|
/// The membership (`etcdserverpb.MemberListResponse`).
#derive(Eq)
pub(all) struct MemberListResponse {
  header : ResponseHeader
  members : Array[Member]
}

///|
pub extend MemberListResponse with Eq::{not_equal, equal}

///|
pub fn MemberListResponse::encode(self : MemberListResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for m in self.members {
    w.message_(2, m.encode())
  }
  w.to_bytes()
}

///|
pub fn MemberListResponse::decode(
  data : Bytes,
) -> MemberListResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = MemberListResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp.members.push(Member::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Promote a learner member `id` to a voting member
/// (`etcdserverpb.MemberPromoteRequest`).
#derive(Eq)
pub(all) struct MemberPromoteRequest {
  id : UInt64
}

///|
pub extend MemberPromoteRequest with Eq::{not_equal, equal}

///|
pub fn MemberPromoteRequest::empty() -> MemberPromoteRequest {
  { id: 0, }
}

///|
pub fn MemberPromoteRequest::encode(self : MemberPromoteRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.id != 0 {
    w.uint64(1, self.id)
  }
  w.to_bytes()
}

///|
pub fn MemberPromoteRequest::decode(
  data : Bytes,
) -> MemberPromoteRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = MemberPromoteRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => req = { id: r.read_uint64(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn MemberPromoteResponse::empty() -> MemberPromoteResponse {
  { header: ResponseHeader::empty(), members: [], }
}

///|
/// The membership after a promotion (`etcdserverpb.MemberPromoteResponse`).
#derive(Eq)
pub(all) struct MemberPromoteResponse {
  header : ResponseHeader
  members : Array[Member]
}

///|
pub extend MemberPromoteResponse with Eq::{not_equal, equal}

///|
pub fn MemberPromoteResponse::encode(self : MemberPromoteResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for m in self.members {
    w.message_(2, m.encode())
  }
  w.to_bytes()
}

///|
pub fn MemberPromoteResponse::decode(
  data : Bytes,
) -> MemberPromoteResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = MemberPromoteResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp.members.push(Member::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  resp
}
