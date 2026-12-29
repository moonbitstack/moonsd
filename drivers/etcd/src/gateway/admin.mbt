// The messages of etcd's auth, maintenance, cluster, lock and election services, as
// the HTTP/JSON gateway names their fields. One entry per message; `gateway_json.mbt`
// reads it in both directions, and `scripts/check_field_numbers.py` checks it
// against etcd's .proto files.

///|
fn admin_message_fields(name : String) -> Array[JsonField]? {
  match name {
    "StatusRequest" => Some([])
    "DefragmentRequest" => Some([])
    "AuthUserListRequest" => Some([])
    "AuthStatusRequest" => Some([])
    "AuthRoleListRequest" => Some([])
    "AuthEnableRequest" => Some([])
    "AuthDisableRequest" => Some([])
    "AuthenticateRequest" =>
      Some([
        { number: 1, name: "name", kind: Str, presence: false, },
        { number: 2, name: "password", kind: Str, presence: false, },
      ])
    "AuthenticateResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "token", kind: Str, presence: false, },
      ])
    "AuthEnableResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthDisableResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthStatusResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "enabled", kind: Bool, presence: false, },
        { number: 3, name: "authRevision", kind: UInt64, presence: false, },
      ])
    "AuthUserAddRequest" =>
      Some([
        { number: 1, name: "name", kind: Str, presence: false, },
        { number: 2, name: "password", kind: Str, presence: false, },
        {
          number: 3,
          name: "options",
          kind: Message("UserAddOptions"),
          presence: false,
        },
        { number: 4, name: "hashedPassword", kind: Str, presence: false, },
      ])
    "AuthUserAddResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "UserAddOptions" =>
      Some([{ number: 1, name: "no_password", kind: Bool, presence: false, }])
    "AuthUserGetRequest" =>
      Some([{ number: 1, name: "name", kind: Str, presence: false, }])
    "AuthUserGetResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "roles", kind: Rep(Str), presence: false, },
      ])
    "AuthUserListResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "users", kind: Rep(Str), presence: false, },
      ])
    "AuthUserDeleteRequest" =>
      Some([{ number: 1, name: "name", kind: Str, presence: false, }])
    "AuthUserDeleteResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthUserChangePasswordRequest" =>
      Some([
        { number: 1, name: "name", kind: Str, presence: false, },
        { number: 2, name: "password", kind: Str, presence: false, },
        { number: 3, name: "hashedPassword", kind: Str, presence: false, },
      ])
    "AuthUserChangePasswordResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthUserGrantRoleRequest" =>
      Some([
        { number: 1, name: "user", kind: Str, presence: false, },
        { number: 2, name: "role", kind: Str, presence: false, },
      ])
    "AuthUserGrantRoleResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthUserRevokeRoleRequest" =>
      Some([
        { number: 1, name: "name", kind: Str, presence: false, },
        { number: 2, name: "role", kind: Str, presence: false, },
      ])
    "AuthUserRevokeRoleResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthRoleAddRequest" =>
      Some([{ number: 1, name: "name", kind: Str, presence: false, }])
    "AuthRoleAddResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthRoleGetRequest" =>
      Some([{ number: 1, name: "role", kind: Str, presence: false, }])
    "AuthRoleGetResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        {
          number: 2,
          name: "perm",
          kind: Rep(Message("Permission")),
          presence: false,
        },
      ])
    "AuthRoleListResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "roles", kind: Rep(Str), presence: false, },
      ])
    "AuthRoleDeleteRequest" =>
      Some([{ number: 1, name: "role", kind: Str, presence: false, }])
    "AuthRoleDeleteResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthRoleGrantPermissionRequest" =>
      Some([
        { number: 1, name: "name", kind: Str, presence: false, },
        {
          number: 2,
          name: "perm",
          kind: Message("Permission"),
          presence: false,
        },
      ])
    "AuthRoleGrantPermissionResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    "AuthRoleRevokePermissionRequest" =>
      Some([
        { number: 1, name: "role", kind: Str, presence: false, },
        { number: 2, name: "key", kind: Bytes, presence: false, },
        { number: 3, name: "range_end", kind: Bytes, presence: false, },
      ])
    "AuthRoleRevokePermissionResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
      ])
    _ => None
  }
}
