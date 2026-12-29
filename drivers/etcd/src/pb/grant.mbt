// Password change and user-role binding messages (etcdserverpb.Auth).

///|
/// Change a user's password (`etcdserverpb.AuthUserChangePasswordRequest`).
#derive(Eq)
pub(all) struct AuthUserChangePasswordRequest {
  name : String
  password : String
}

///|
pub extend AuthUserChangePasswordRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserChangePasswordRequest::empty() -> AuthUserChangePasswordRequest {
  { name: "", password: "", }
}

///|
pub fn AuthUserChangePasswordRequest::encode(
  self : AuthUserChangePasswordRequest,
) -> Bytes {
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
pub fn AuthUserChangePasswordRequest::decode(
  data : Bytes,
) -> AuthUserChangePasswordRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserChangePasswordRequest::empty()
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
pub fn AuthUserChangePasswordResponse::empty() -> AuthUserChangePasswordResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Changed-password reply (`etcdserverpb.AuthUserChangePasswordResponse`).
#derive(Eq)
pub(all) struct AuthUserChangePasswordResponse {
  header : ResponseHeader
}

///|
pub extend AuthUserChangePasswordResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserChangePasswordResponse::encode(
  self : AuthUserChangePasswordResponse,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserChangePasswordResponse::decode(
  data : Bytes,
) -> AuthUserChangePasswordResponse raise @proto.Refused {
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
/// Grant a role to a user (`etcdserverpb.AuthUserGrantRoleRequest`).
#derive(Eq)
pub(all) struct AuthUserGrantRoleRequest {
  user : String
  role : String
}

///|
pub extend AuthUserGrantRoleRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserGrantRoleRequest::empty() -> AuthUserGrantRoleRequest {
  { user: "", role: "", }
}

///|
pub fn AuthUserGrantRoleRequest::encode(
  self : AuthUserGrantRoleRequest,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.user.length() > 0 {
    w.string_(1, self.user)
  }
  if self.role.length() > 0 {
    w.string_(2, self.role)
  }
  w.to_bytes()
}

///|
pub fn AuthUserGrantRoleRequest::decode(
  data : Bytes,
) -> AuthUserGrantRoleRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserGrantRoleRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, user: r.read_string(), }
      (2, LengthDelimited) => req = { ..req, role: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthUserGrantRoleResponse::empty() -> AuthUserGrantRoleResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Granted-role reply (`etcdserverpb.AuthUserGrantRoleResponse`).
#derive(Eq)
pub(all) struct AuthUserGrantRoleResponse {
  header : ResponseHeader
}

///|
pub extend AuthUserGrantRoleResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserGrantRoleResponse::encode(
  self : AuthUserGrantRoleResponse,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserGrantRoleResponse::decode(
  data : Bytes,
) -> AuthUserGrantRoleResponse raise @proto.Refused {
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
/// Revoke a role from a user (`etcdserverpb.AuthUserRevokeRoleRequest`).
#derive(Eq)
pub(all) struct AuthUserRevokeRoleRequest {
  name : String
  role : String
}

///|
pub extend AuthUserRevokeRoleRequest with Eq::{not_equal, equal}

///|
pub fn AuthUserRevokeRoleRequest::empty() -> AuthUserRevokeRoleRequest {
  { name: "", role: "", }
}

///|
pub fn AuthUserRevokeRoleRequest::encode(
  self : AuthUserRevokeRoleRequest,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  if self.role.length() > 0 {
    w.string_(2, self.role)
  }
  w.to_bytes()
}

///|
pub fn AuthUserRevokeRoleRequest::decode(
  data : Bytes,
) -> AuthUserRevokeRoleRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthUserRevokeRoleRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, name: r.read_string(), }
      (2, LengthDelimited) => req = { ..req, role: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthUserRevokeRoleResponse::empty() -> AuthUserRevokeRoleResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Revoked-role reply (`etcdserverpb.AuthUserRevokeRoleResponse`).
#derive(Eq)
pub(all) struct AuthUserRevokeRoleResponse {
  header : ResponseHeader
}

///|
pub extend AuthUserRevokeRoleResponse with Eq::{not_equal, equal}

///|
pub fn AuthUserRevokeRoleResponse::encode(
  self : AuthUserRevokeRoleResponse,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthUserRevokeRoleResponse::decode(
  data : Bytes,
) -> AuthUserRevokeRoleResponse raise @proto.Refused {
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
