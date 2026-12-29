// User management messages (etcdserverpb.Auth).

///|
pub fn UserAddOptions::empty() -> UserAddOptions {
  { no_password: false, }
}

///|
/// Options for adding a user (`etcdserverpb.UserAddOptions`).
#derive(Eq)
pub(all) struct UserAddOptions {
  no_password : Bool
}

///|
pub extend UserAddOptions with Eq::{not_equal, equal}

///|
pub fn UserAddOptions::encode(self : UserAddOptions) -> Bytes {
  let w = @proto.Writer::new()
  if self.no_password {
    w.bool_(1, self.no_password)
  }
  w.to_bytes()
}

///|
pub fn UserAddOptions::decode(
  data : Bytes,
) -> UserAddOptions raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut o = UserAddOptions::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => o = { no_password: r.read_bool(), }
      (_, wire) => r.skip(wire)
    }
  }
  o
}

///|
/// Add a user (`etcdserverpb.AuthUserAddRequest`).
#derive(Eq)
pub(all) struct AuthUserAddRequest {
  name : String
  password : String
  options : UserAddOptions
}

///|
pub extend AuthUserAddRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserAddRequest::empty() -> AuthUserAddRequest {
  { name: "", password: "", options: UserAddOptions::empty(), }
}

///|
pub fn AuthUserAddRequest::encode(self : AuthUserAddRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  if self.password.length() > 0 {
    w.string_(2, self.password)
  }
  if self.options != UserAddOptions::empty() {
    w.message_(3, self.options.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserAddRequest::decode(
  data : Bytes,
) -> AuthUserAddRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserAddRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, name: r.read_string(), }
      (2, LengthDelimited) => req = { ..req, password: r.read_string(), }
      (3, LengthDelimited) =>
        req = { ..req, options: UserAddOptions::decode(r.read_bytes()), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthUserAddResponse::empty() -> AuthUserAddResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Added-user reply (`etcdserverpb.AuthUserAddResponse`).
#derive(Eq)
pub(all) struct AuthUserAddResponse {
  header : ResponseHeader
}

///|
pub extend AuthUserAddResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserAddResponse::encode(self : AuthUserAddResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserAddResponse::decode(
  data : Bytes,
) -> AuthUserAddResponse raise @proto.Refused {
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
/// Fetch a user's roles (`etcdserverpb.AuthUserGetRequest`).
#derive(Eq)
pub(all) struct AuthUserGetRequest {
  name : String
}

///|
pub extend AuthUserGetRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserGetRequest::empty() -> AuthUserGetRequest {
  { name: "", }
}

///|
pub fn AuthUserGetRequest::encode(self : AuthUserGetRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  w.to_bytes()
}

///|
pub fn AuthUserGetRequest::decode(
  data : Bytes,
) -> AuthUserGetRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserGetRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { name: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthUserGetResponse::empty() -> AuthUserGetResponse {
  { header: ResponseHeader::empty(), roles: [], }
}

///|
/// A user's roles (`etcdserverpb.AuthUserGetResponse`).
#derive(Eq)
pub(all) struct AuthUserGetResponse {
  header : ResponseHeader
  roles : Array[String]
}

///|
pub extend AuthUserGetResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserGetResponse::encode(self : AuthUserGetResponse) -> Bytes {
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
pub fn AuthUserGetResponse::decode(
  data : Bytes,
) -> AuthUserGetResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthUserGetResponse::empty()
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
pub fn AuthUserListResponse::empty() -> AuthUserListResponse {
  { header: ResponseHeader::empty(), users: [], }
}

///|
/// All user names (`etcdserverpb.AuthUserListResponse`).
#derive(Eq)
pub(all) struct AuthUserListResponse {
  header : ResponseHeader
  users : Array[String]
}

///|
pub extend AuthUserListResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserListResponse::encode(self : AuthUserListResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for u in self.users {
    w.string_(2, u)
  }
  w.to_bytes()
}

///|
pub fn AuthUserListResponse::decode(
  data : Bytes,
) -> AuthUserListResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthUserListResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp.users.push(r.read_string())
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Delete a user (`etcdserverpb.AuthUserDeleteRequest`).
#derive(Eq)
pub(all) struct AuthUserDeleteRequest {
  name : String
}

///|
pub extend AuthUserDeleteRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserDeleteRequest::empty() -> AuthUserDeleteRequest {
  { name: "", }
}

///|
pub fn AuthUserDeleteRequest::encode(self : AuthUserDeleteRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  w.to_bytes()
}

///|
pub fn AuthUserDeleteRequest::decode(
  data : Bytes,
) -> AuthUserDeleteRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserDeleteRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { name: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthUserDeleteResponse::empty() -> AuthUserDeleteResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Deleted-user reply (`etcdserverpb.AuthUserDeleteResponse`).
#derive(Eq)
pub(all) struct AuthUserDeleteResponse {
  header : ResponseHeader
}

///|
pub extend AuthUserDeleteResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserDeleteResponse::encode(self : AuthUserDeleteResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserDeleteResponse::decode(
  data : Bytes,
) -> AuthUserDeleteResponse raise @proto.Refused {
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
