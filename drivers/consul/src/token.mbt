///|
/// A handle to the ACL API: tokens (the credentials calls carry), policies
/// (rule sets), roles (policy groupings), auth methods and binding rules.
pub struct ACL {
  client : Client
}

///|
/// A link from a token to a policy, by id or name.
pub(all) struct ACLTokenPolicyLink {
  id : String?
  name : String?
}

///|
/// A link from a token to a role, by id or name.
pub(all) struct ACLTokenRoleLink {
  id : String?
  name : String?
}

///|
/// A token: its `accessor_id` (for reference) and `secret_id` (for calls), the
/// `policies` and `roles` it binds, whether it is `is_local` to one datacenter,
/// and its `description` and `hash`.
pub(all) struct ACLToken {
  id : String?
  accessor_id : String?
  secret_id : String?
  description : String?
  policies : Array[ACLTokenPolicyLink]?
  roles : Array[ACLTokenRoleLink]?
  is_local : Bool?
  ns : String?
  partition : String?
  hash : String?
  expiration_time : String?
}

///|
/// A link from a role to a policy, by id or name.
pub(all) struct ACLRolePolicyLink {
  id : String?
  name : String?
}

///|
/// A role: a `name` grouping `policies`, plus its `description` and `hash`.
pub(all) struct ACLRole {
  id : String?
  name : String?
  description : String?
  policies : Array[ACLRolePolicyLink]?
  ns : String?
  partition : String?
  hash : String?
}

///|
/// A token's id for path building: its accessor id, else its id.
fn token_id(t : ACLToken) -> String {
  match t.accessor_id {
    Some(a) => a
    None =>
      match t.id {
        Some(i) => i
        None => ""
      }
  }
}

///|
/// Token policy links as a JSON array.
fn token_policy_links_to_json(links : Array[ACLTokenPolicyLink]) -> Json {
  let arr : Array[Json] = []
  for l in links {
    let m = jobj()
    put_str(m, "ID", l.id)
    put_str(m, "Name", l.name)
    arr.push(@json.to_json(m))
  }
  @json.to_json(arr)
}

///|
/// Token role links as a JSON array.
fn token_role_links_to_json(links : Array[ACLTokenRoleLink]) -> Json {
  let arr : Array[Json] = []
  for l in links {
    let m = jobj()
    put_str(m, "ID", l.id)
    put_str(m, "Name", l.name)
    arr.push(@json.to_json(m))
  }
  @json.to_json(arr)
}

///|
/// An `ACLToken` as its write body.
fn acl_token_to_json(t : ACLToken) -> Json {
  let m = jobj()
  put_str(m, "ID", t.id)
  put_str(m, "AccessorID", t.accessor_id)
  put_str(m, "SecretID", t.secret_id)
  put_str(m, "Description", t.description)
  match t.policies {
    Some(ps) => m["Policies"] = token_policy_links_to_json(ps)
    None => ()
  }
  match t.roles {
    Some(rs) => m["Roles"] = token_role_links_to_json(rs)
    None => ()
  }
  put_bool(m, "Local", t.is_local)
  put_str(m, "Namespace", t.ns)
  put_str(m, "Partition", t.partition)
  put_str(m, "ExpirationTime", t.expiration_time)
  @json.to_json(m)
}

///|
/// An `ACLToken` from its JSON object.
fn acl_token_of(j : Json) -> ACLToken {
  let m = json_map(j)
  let policies : Array[ACLTokenPolicyLink] = []
  for item in jarray(m, "Policies") {
    let pm = json_map(item)
    policies.push({ id: jstr_opt(pm, "ID"), name: jstr_opt(pm, "Name"), })
  }
  let roles : Array[ACLTokenRoleLink] = []
  for item in jarray(m, "Roles") {
    let rm = json_map(item)
    roles.push({ id: jstr_opt(rm, "ID"), name: jstr_opt(rm, "Name"), })
  }
  {
    id: jstr_opt(m, "ID"),
    accessor_id: jstr_opt(m, "AccessorID"),
    secret_id: jstr_opt(m, "SecretID"),
    description: jstr_opt(m, "Description"),
    policies: if policies.length() == 0 {
      None
    } else {
      Some(policies)
    },
    roles: if roles.length() == 0 {
      None
    } else {
      Some(roles)
    },
    is_local: jbool_opt(m, "Local"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    hash: jstr_opt(m, "Hash"),
    expiration_time: jstr_opt(m, "ExpirationTime"),
  }
}

///|
/// An `ACLRole` as its write body.
fn acl_role_to_json(r : ACLRole) -> Json {
  let m = jobj()
  put_str(m, "ID", r.id)
  put_str(m, "Name", r.name)
  put_str(m, "Description", r.description)
  match r.policies {
    Some(ps) => {
      let arr : Array[Json] = []
      for l in ps {
        let lm = jobj()
        put_str(lm, "ID", l.id)
        put_str(lm, "Name", l.name)
        arr.push(@json.to_json(lm))
      }
      m["Policies"] = @json.to_json(arr)
    }
    None => ()
  }
  put_str(m, "Namespace", r.ns)
  put_str(m, "Partition", r.partition)
  @json.to_json(m)
}

///|
/// An `ACLRole` from its JSON object.
fn acl_role_of(j : Json) -> ACLRole {
  let m = json_map(j)
  let policies : Array[ACLRolePolicyLink] = []
  for item in jarray(m, "Policies") {
    let pm = json_map(item)
    policies.push({ id: jstr_opt(pm, "ID"), name: jstr_opt(pm, "Name"), })
  }
  {
    id: jstr_opt(m, "ID"),
    name: jstr_opt(m, "Name"),
    description: jstr_opt(m, "Description"),
    policies: if policies.length() == 0 {
      None
    } else {
      Some(policies)
    },
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    hash: jstr_opt(m, "Hash"),
  }
}

///|
/// Create a token.
pub async fn ACL::token_create(
  self : ACL,
  token : ACLToken,
  options~ : WriteOptions = default_write_options,
) -> (ACLToken, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_token_to_json(token)))
  let (json, meta) = self.client.do_put("/v1/acl/token", body, options, [])
  (acl_token_of(json), meta)
}

///|
/// Update a token.
pub async fn ACL::token_update(
  self : ACL,
  token : ACLToken,
  options~ : WriteOptions = default_write_options,
) -> (ACLToken, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_token_to_json(token)))
  let (json, meta) = self.client.do_put(
    "/v1/acl/token/" + url_encode(token_id(token)),
    body,
    options,
    [],
  )
  (acl_token_of(json), meta)
}

///|
/// Read a token by id or accessor id.
pub async fn ACL::token_read(
  self : ACL,
  id : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLToken, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/token/" + url_encode(id),
    options,
    [],
  )
  (acl_token_of(json), meta)
}

///|
/// Read the token the client is authenticated with.
pub async fn ACL::token_read_self(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (ACLToken, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/token/self", options, [])
  (acl_token_of(json), meta)
}

///|
/// List tokens.
pub async fn ACL::token_list(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (Array[ACLToken], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/tokens", options, []) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ACLToken] = []
  for item in json_array(json) {
    out.push(acl_token_of(item))
  }
  (out, meta)
}

///|
/// Clone a token, returning a new one with the same policies and roles.
pub async fn ACL::token_clone(
  self : ACL,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> (ACLToken, WriteMeta) raise Refused {
  let (json, meta) = self.client.do_put(
    "/v1/acl/token/" + url_encode(id) + "/clone",
    b"",
    options,
    [],
  )
  (acl_token_of(json), meta)
}

///|
/// Delete a token by id or accessor id.
pub async fn ACL::token_delete(
  self : ACL,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/acl/token/" + url_encode(id),
    options,
    [],
  )
  meta
}

///|
/// Create a role.
pub async fn ACL::role_create(
  self : ACL,
  role : ACLRole,
  options~ : WriteOptions = default_write_options,
) -> (ACLRole, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_role_to_json(role)))
  let (json, meta) = self.client.do_put("/v1/acl/role", body, options, [])
  (acl_role_of(json), meta)
}

///|
/// Update a role.
pub async fn ACL::role_update(
  self : ACL,
  role : ACLRole,
  options~ : WriteOptions = default_write_options,
) -> (ACLRole, WriteMeta) raise Refused {
  let id = match role.id {
    Some(i) => i
    None => raise Refused::Param("acl.role_update: role.id is required")
  }
  let body = @utf8.encode(@moonjson.dumps(acl_role_to_json(role)))
  let (json, meta) = self.client.do_put(
    "/v1/acl/role/" + url_encode(id),
    body,
    options,
    [],
  )
  (acl_role_of(json), meta)
}

///|
/// Read a role by id or name.
pub async fn ACL::role_read(
  self : ACL,
  id : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLRole, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/role/" + url_encode(id),
    options,
    [],
  )
  (acl_role_of(json), meta)
}

///|
/// Read a role by name.
pub async fn ACL::role_read_by_name(
  self : ACL,
  name : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLRole, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/role/name/" + url_encode(name),
    options,
    [],
  )
  (acl_role_of(json), meta)
}

///|
/// List roles.
pub async fn ACL::role_list(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (Array[ACLRole], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/roles", options, []) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ACLRole] = []
  for item in json_array(json) {
    out.push(acl_role_of(item))
  }
  (out, meta)
}

///|
/// Delete a role by id or name.
pub async fn ACL::role_delete(
  self : ACL,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/acl/role/" + url_encode(id),
    options,
    [],
  )
  meta
}
