// Role permission grant and revoke messages (etcdserverpb.Auth).

///|
/// Grant a permission to a role (`etcdserverpb.AuthRoleGrantPermissionRequest`).
#derive(Eq)
pub(all) struct AuthRoleGrantPermissionRequest {
  name : String
  perm : Permission
}

///|
pub extend AuthRoleGrantPermissionRequest with Eq::{not_equal, equal}

///|
pub fn AuthRoleGrantPermissionRequest::empty() -> AuthRoleGrantPermissionRequest {
  { name: "", perm: Permission::empty(), }
}

///|
pub fn AuthRoleGrantPermissionRequest::encode(
  self : AuthRoleGrantPermissionRequest,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.name.length() > 0 {
    w.string_(1, self.name)
  }
  if self.perm != Permission::empty() {
    w.message_(2, self.perm.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleGrantPermissionRequest::decode(
  data : Bytes,
) -> AuthRoleGrantPermissionRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthRoleGrantPermissionRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, name: r.read_string(), }
      (2, LengthDelimited) =>
        req = { ..req, perm: Permission::decode(r.read_bytes()), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthRoleGrantPermissionResponse::empty() -> AuthRoleGrantPermissionResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Granted-permission reply (`etcdserverpb.AuthRoleGrantPermissionResponse`).
#derive(Eq)
pub(all) struct AuthRoleGrantPermissionResponse {
  header : ResponseHeader
}

///|
pub extend AuthRoleGrantPermissionResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleGrantPermissionResponse::encode(
  self : AuthRoleGrantPermissionResponse,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleGrantPermissionResponse::decode(
  data : Bytes,
) -> AuthRoleGrantPermissionResponse raise @proto.Refused {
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
/// Revoke a permission from a role (`etcdserverpb.AuthRoleRevokePermissionRequest`).
#derive(Eq)
pub(all) struct AuthRoleRevokePermissionRequest {
  role : String
  key : Bytes
  range_end : Bytes
}

///|
pub extend AuthRoleRevokePermissionRequest with Eq::{not_equal, equal}

///|
pub fn AuthRoleRevokePermissionRequest::empty() -> AuthRoleRevokePermissionRequest {
  { role: "", key: b"", range_end: b"", }
}

///|
pub fn AuthRoleRevokePermissionRequest::encode(
  self : AuthRoleRevokePermissionRequest,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.role.length() > 0 {
    w.string_(1, self.role)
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
pub fn AuthRoleRevokePermissionRequest::decode(
  data : Bytes,
) -> AuthRoleRevokePermissionRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AuthRoleRevokePermissionRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => req = { ..req, role: r.read_string(), }
      (2, LengthDelimited) => req = { ..req, key: r.read_bytes(), }
      (3, LengthDelimited) => req = { ..req, range_end: r.read_bytes(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AuthRoleRevokePermissionResponse::empty() -> AuthRoleRevokePermissionResponse {
  { header: ResponseHeader::empty(), }
}

///|
/// Revoked-permission reply (`etcdserverpb.AuthRoleRevokePermissionResponse`).
#derive(Eq)
pub(all) struct AuthRoleRevokePermissionResponse {
  header : ResponseHeader
}

///|
pub extend AuthRoleRevokePermissionResponse with Eq::{not_equal, equal}

///|
pub fn AuthRoleRevokePermissionResponse::encode(
  self : AuthRoleRevokePermissionResponse,
) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  w.to_bytes()
}

///|
pub fn AuthRoleRevokePermissionResponse::decode(
  data : Bytes,
) -> AuthRoleRevokePermissionResponse raise @proto.Refused {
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
