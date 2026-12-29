///|
/// An auth method: a `name` and `kind` (e.g. `jwt`, `kubernetes`), its
/// `config`, and its `description`.
pub(all) struct ACLAuthMethod {
  name : String?
  kind : String?
  description : String?
  config : Map[String, Json]?
  ns : String?
  partition : String?
}

///|
/// A binding rule: selects identities from an auth method and maps them to a
/// `bind_type`/`bind_name` via `selector`.
pub(all) struct ACLBindingRule {
  id : String?
  description : String?
  auth_method : String?
  selector : String?
  bind_type : String?
  bind_name : String?
  ns : String?
  partition : String?
}

///|
/// Parameters for `token_login`.
pub(all) struct ACLLoginParams {
  auth_method : String?
  bearer_token : String?
  token_metadata : Map[String, String]?
}

///|
/// An `ACLAuthMethod` as its write body (the kind is carried as `Type`).
fn acl_auth_method_to_json(a : ACLAuthMethod) -> Json {
  let m = jobj()
  put_str(m, "Name", a.name)
  put_str(m, "Type", a.kind)
  put_str(m, "Description", a.description)
  match a.config {
    Some(cf) => m["Config"] = Json::object(cf)
    None => ()
  }
  put_str(m, "Namespace", a.ns)
  put_str(m, "Partition", a.partition)
  @json.to_json(m)
}

///|
/// An `ACLAuthMethod` from its JSON object.
fn acl_auth_method_of(j : Json) -> ACLAuthMethod {
  let m = json_map(j)
  {
    name: jstr_opt(m, "Name"),
    kind: jstr_opt(m, "Type"),
    description: jstr_opt(m, "Description"),
    config: jobj_opt(m, "Config"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
  }
}

///|
/// An `ACLBindingRule` as its write body.
fn acl_binding_rule_to_json(r : ACLBindingRule) -> Json {
  let m = jobj()
  put_str(m, "ID", r.id)
  put_str(m, "Description", r.description)
  put_str(m, "AuthMethod", r.auth_method)
  put_str(m, "Selector", r.selector)
  put_str(m, "BindType", r.bind_type)
  put_str(m, "BindName", r.bind_name)
  put_str(m, "Namespace", r.ns)
  put_str(m, "Partition", r.partition)
  @json.to_json(m)
}

///|
/// An `ACLBindingRule` from its JSON object.
fn acl_binding_rule_of(j : Json) -> ACLBindingRule {
  let m = json_map(j)
  {
    id: jstr_opt(m, "ID"),
    description: jstr_opt(m, "Description"),
    auth_method: jstr_opt(m, "AuthMethod"),
    selector: jstr_opt(m, "Selector"),
    bind_type: jstr_opt(m, "BindType"),
    bind_name: jstr_opt(m, "BindName"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
  }
}

///|
/// An `ACLLoginParams` as its write body.
fn acl_login_params_to_json(p : ACLLoginParams) -> Json {
  let m = jobj()
  put_str(m, "AuthMethod", p.auth_method)
  put_str(m, "BearerToken", p.bearer_token)
  match p.token_metadata {
    Some(md) => m["Meta"] = map_to_json(md)
    None => ()
  }
  @json.to_json(m)
}

///|
/// Exchange an auth-method `bearer_token` for a Consul token.
pub async fn ACL::token_login(
  self : ACL,
  params : ACLLoginParams,
  options~ : WriteOptions = default_write_options,
) -> (ACLToken, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_login_params_to_json(params)))
  let (json, meta) = self.client.do_post("/v1/acl/login", body, options, [])
  (acl_token_of(json), meta)
}

///|
/// Drop the token the client is authenticated with.
pub async fn ACL::token_logout(
  self : ACL,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_post("/v1/acl/logout", b"", options, [])
  meta
}

///|
/// Create an auth method.
pub async fn ACL::auth_method_create(
  self : ACL,
  entry : ACLAuthMethod,
  options~ : WriteOptions = default_write_options,
) -> (ACLAuthMethod, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_auth_method_to_json(entry)))
  let (json, meta) = self.client.do_put("/v1/acl/auth-method", body, options, [])
  (acl_auth_method_of(json), meta)
}

///|
/// Update an auth method.
pub async fn ACL::auth_method_update(
  self : ACL,
  entry : ACLAuthMethod,
  options~ : WriteOptions = default_write_options,
) -> (ACLAuthMethod, WriteMeta) raise Refused {
  let name = match entry.name {
    Some(n) => n
    None => raise Refused::Param("acl.auth_method_update: name is required")
  }
  let body = @utf8.encode(@moonjson.dumps(acl_auth_method_to_json(entry)))
  let (json, meta) = self.client.do_put(
    "/v1/acl/auth-method/" + url_encode(name),
    body,
    options,
    [],
  )
  (acl_auth_method_of(json), meta)
}

///|
/// Read an auth method by name.
pub async fn ACL::auth_method_read(
  self : ACL,
  name : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLAuthMethod, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/auth-method/" + url_encode(name),
    options,
    [],
  )
  (acl_auth_method_of(json), meta)
}

///|
/// List auth methods.
pub async fn ACL::auth_method_list(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (Array[ACLAuthMethod], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/auth-methods", options, []) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ACLAuthMethod] = []
  for item in json_array(json) {
    out.push(acl_auth_method_of(item))
  }
  (out, meta)
}

///|
/// Delete an auth method by name.
pub async fn ACL::auth_method_delete(
  self : ACL,
  name : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/acl/auth-method/" + url_encode(name),
    options,
    [],
  )
  meta
}

///|
/// Create a binding rule.
pub async fn ACL::binding_rule_create(
  self : ACL,
  rule : ACLBindingRule,
  options~ : WriteOptions = default_write_options,
) -> (ACLBindingRule, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_binding_rule_to_json(rule)))
  let (json, meta) = self.client.do_put("/v1/acl/binding-rule", body, options, [])
  (acl_binding_rule_of(json), meta)
}

///|
/// Update a binding rule.
pub async fn ACL::binding_rule_update(
  self : ACL,
  rule : ACLBindingRule,
  options~ : WriteOptions = default_write_options,
) -> (ACLBindingRule, WriteMeta) raise Refused {
  let id = match rule.id {
    Some(i) => i
    None => raise Refused::Param("acl.binding_rule_update: id is required")
  }
  let body = @utf8.encode(@moonjson.dumps(acl_binding_rule_to_json(rule)))
  let (json, meta) = self.client.do_put(
    "/v1/acl/binding-rule/" + url_encode(id),
    body,
    options,
    [],
  )
  (acl_binding_rule_of(json), meta)
}

///|
/// Read a binding rule by id.
pub async fn ACL::binding_rule_read(
  self : ACL,
  id : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLBindingRule, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/binding-rule/" + url_encode(id),
    options,
    [],
  )
  (acl_binding_rule_of(json), meta)
}

///|
/// List binding rules.
pub async fn ACL::binding_rule_list(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (Array[ACLBindingRule], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/binding-rules", options, []) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ACLBindingRule] = []
  for item in json_array(json) {
    out.push(acl_binding_rule_of(item))
  }
  (out, meta)
}

///|
/// Delete a binding rule by id.
pub async fn ACL::binding_rule_delete(
  self : ACL,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/acl/binding-rule/" + url_encode(id),
    options,
    [],
  )
  meta
}
