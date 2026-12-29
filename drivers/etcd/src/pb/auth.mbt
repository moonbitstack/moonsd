// The Auth service (`etcdserverpb`): users, roles, and the permissions granted to
// them. Field numbers follow etcd's `auth.proto`.

///|
/// The kind of access a `Permission` grants (`etcdserverpb.Permission.Type`).
#derive(Eq)
pub(all) enum PermissionType {
  Read = 0
  Write = 1
  ReadWrite = 2
}

///|
pub extend PermissionType with Eq::{not_equal, equal}

///|
pub fn PermissionType::to_int(self : PermissionType) -> Int32 {
  match self {
    Read => 0
    Write => 1
    ReadWrite => 2
  }
}

///|
pub fn PermissionType::from_int(n : Int32) -> PermissionType {
  if n == 1 {
    Write
  } else if n == 2 {
    ReadWrite
  } else {
    Read
  }
}

///|
/// A grant over `[key, range_end)` (`etcdserverpb.Permission`).
#derive(Eq)
pub(all) struct Permission {
  key : Bytes
  range_end : Bytes
  perm_type : PermissionType
}

///|
pub extend Permission with Eq::{not_equal, equal}

///|
pub fn Permission::empty() -> Permission {
  { key: b"", range_end: b"", perm_type: Read, }
}

///|
pub fn Permission::encode(self : Permission) -> Bytes {
  let w = @proto.Writer::new()
  if self.perm_type.to_int() != 0 {
    w.enum_(1, self.perm_type.to_int())
  }
  if self.key.length() > 0 {
    w.bytes_(2, self.key)
  }
  if self.range_end.length() > 0 {
    w.bytes_(3, self.range_end)
  }
  w.to_bytes()
}

///|
pub fn Permission::decode(data : Bytes) -> Permission raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut p = Permission::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) =>
        p = { ..p, perm_type: PermissionType::from_int(r.read_int32()), }
      (2, LengthDelimited) => p = { ..p, key: r.read_bytes(), }
      (3, LengthDelimited) => p = { ..p, range_end: r.read_bytes(), }
      (_, wire) => r.skip(wire)
    }
  }
  p
}

///|
pub fn AuthEnableResponse::empty() -> AuthEnableResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Enable authentication (`etcdserverpb.AuthEnableResponse`).
#derive(Eq)
pub(all) struct AuthEnableResponse {
  header : ResponseHeader
}

///|
pub extend AuthEnableResponse with Eq::{not_equal, equal}

///|
pub fn AuthEnableResponse::encode(self : AuthEnableResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthEnableResponse::decode(
  data : Bytes,
) -> AuthEnableResponse raise @proto.Refused {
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
pub fn AuthDisableResponse::empty() -> AuthDisableResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Disable authentication (`etcdserverpb.AuthDisableResponse`).
#derive(Eq)
pub(all) struct AuthDisableResponse {
  header : ResponseHeader
}

///|
pub extend AuthDisableResponse with Eq::{not_equal, equal}

///|
pub fn AuthDisableResponse::encode(self : AuthDisableResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthDisableResponse::decode(
  data : Bytes,
) -> AuthDisableResponse raise @proto.Refused {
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
pub fn AuthStatusResponse::empty() -> AuthStatusResponse {
  { header: ResponseHeader::empty(), enabled: false, auth_revision: 0, }
}

///|
/// Whether authentication is on and the current auth revision
/// (`etcdserverpb.AuthStatusResponse`).
#derive(Eq)
pub(all) struct AuthStatusResponse {
  header : ResponseHeader
  enabled : Bool
  auth_revision : Int64
}

///|
pub extend AuthStatusResponse with Eq::{not_equal, equal}

///|
pub fn AuthStatusResponse::encode(self : AuthStatusResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.enabled {
    w.bool_(2, self.enabled)
  }
  if self.auth_revision != 0 {
    w.int64(3, self.auth_revision)
  }
  w.to_bytes()
}

///|
pub fn AuthStatusResponse::decode(
  data : Bytes,
) -> AuthStatusResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthStatusResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, Varint) => resp = { ..resp, enabled: r.read_bool(), }
      (3, Varint) => resp = { ..resp, auth_revision: r.read_int64(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}

///|
/// Exchange a name and password for a token (`etcdserverpb.AuthenticateRequest`).
#derive(Eq)
pub(all) struct AuthenticateRequest {
  name : String
  password : String
}

///|
pub extend AuthenticateRequest with Eq::{not_equal, equal}

///|
pub fn AuthenticateRequest::empty() -> AuthenticateRequest {
  { name: "", password: "", }
}

///|
pub fn AuthenticateRequest::encode(self : AuthenticateRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  if self.password.length() > 0 {
    w.string_(2, self.password)
  }
  w.to_bytes()
}

///|
pub fn AuthenticateRequest::decode(
  data : Bytes,
) -> AuthenticateRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthenticateRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, name: r.read_string(), }
      (2, LengthDelimited) => req = { ..req, password: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthenticateResponse::empty() -> AuthenticateResponse {
  { header: ResponseHeader::empty(), token: "", }
}

///|
/// The issued token (`etcdserverpb.AuthenticateResponse`).
#derive(Eq)
pub(all) struct AuthenticateResponse {
  header : ResponseHeader
  token : String
}

///|
pub extend AuthenticateResponse with Eq::{not_equal, equal}

///|
pub fn AuthenticateResponse::encode(self : AuthenticateResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.token.length() > 0 {
    w.string_(2, self.token)
  }
  w.to_bytes()
}

///|
pub fn AuthenticateResponse::decode(
  data : Bytes,
) -> AuthenticateResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = AuthenticateResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp = { ..resp, token: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}
