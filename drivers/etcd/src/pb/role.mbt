// Role management messages (etcdserverpb.Auth).

///|
/// Add a role (`etcdserverpb.AuthRoleAddRequest`).
#derive(Eq)
pub(all) struct AuthRoleAddRequest {
  name : String
}

///|
pub extend AuthRoleAddRequest with Eq::{not_equal, equal}

///|
pub fn AuthRoleAddRequest::empty() -> AuthRoleAddRequest {
  { name: "", }
}

///|
pub fn AuthRoleAddRequest::encode(self : AuthRoleAddRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  w.to_bytes()
}

///|
pub fn AuthRoleAddRequest::decode(
  data : Bytes,
) -> AuthRoleAddRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthRoleAddRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { name: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthRoleAddResponse::empty() -> AuthRoleAddResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Added-role reply (`etcdserverpb.AuthRoleAddResponse`).
#derive(Eq)
pub(all) struct AuthRoleAddResponse {
  header : ResponseHeader
}

///|
pub extend AuthRoleAddResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleAddResponse::encode(self : AuthRoleAddResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleAddResponse::decode(
  data : Bytes,
) -> AuthRoleAddResponse raise @proto.Refused {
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
/// Fetch a role's permissions (`etcdserverpb.AuthRoleGetRequest`).
#derive(Eq)
pub(all) struct AuthRoleGetRequest {
  role : String
}

///|
pub extend AuthRoleGetRequest with Eq::{not_equal, equal}

///|
pub fn AuthRoleGetRequest::empty() -> AuthRoleGetRequest {
  { role: "", }
}

///|
pub fn AuthRoleGetRequest::encode(self : AuthRoleGetRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.role.length() > 0 {
    w.string_(1, self.role)
  }
  w.to_bytes()
}

///|
pub fn AuthRoleGetRequest::decode(
  data : Bytes,
) -> AuthRoleGetRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthRoleGetRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { role: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthRoleGetResponse::empty() -> AuthRoleGetResponse {
  { header: ResponseHeader::empty(), perm: [], }
}

///|
/// A role's permissions (`etcdserverpb.AuthRoleGetResponse`).
#derive(Eq)
pub(all) struct AuthRoleGetResponse {
  header : ResponseHeader
  perm : Array[Permission]
}

///|
pub extend AuthRoleGetResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleGetResponse::encode(self : AuthRoleGetResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for p in self.perm {
    w.message_(2, p.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleGetResponse::decode(
  data : Bytes,
) -> AuthRoleGetResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthRoleGetResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp.perm.push(Permission::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
pub fn AuthRoleListResponse::empty() -> AuthRoleListResponse {
  { header: ResponseHeader::empty(), roles: [], }
}

///|
/// All role names (`etcdserverpb.AuthRoleListResponse`).
#derive(Eq)
pub(all) struct AuthRoleListResponse {
  header : ResponseHeader
  roles : Array[String]
}

///|
pub extend AuthRoleListResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleListResponse::encode(self : AuthRoleListResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for rname in self.roles {
    w.string_(2, rname)
  }
  w.to_bytes()
}

///|
pub fn AuthRoleListResponse::decode(
  data : Bytes,
) -> AuthRoleListResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthRoleListResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp.roles.push(r.read_string())
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Delete a role (`etcdserverpb.AuthRoleDeleteRequest`).
#derive(Eq)
pub(all) struct AuthRoleDeleteRequest {
  role : String
}

///|
pub extend AuthRoleDeleteRequest with Eq::{not_equal, equal}

///|
pub fn AuthRoleDeleteRequest::empty() -> AuthRoleDeleteRequest {
  { role: "", }
}

///|
pub fn AuthRoleDeleteRequest::encode(self : AuthRoleDeleteRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.role.length() > 0 {
    w.string_(1, self.role)
  }
  w.to_bytes()
}

///|
pub fn AuthRoleDeleteRequest::decode(
  data : Bytes,
) -> AuthRoleDeleteRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthRoleDeleteRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { role: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthRoleDeleteResponse::empty() -> AuthRoleDeleteResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Deleted-role reply (`etcdserverpb.AuthRoleDeleteResponse`).
#derive(Eq)
pub(all) struct AuthRoleDeleteResponse {
  header : ResponseHeader
}

///|
pub extend AuthRoleDeleteResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleDeleteResponse::encode(self : AuthRoleDeleteResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleDeleteResponse::decode(
  data : Bytes,
) -> AuthRoleDeleteResponse raise @proto.Refused {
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
