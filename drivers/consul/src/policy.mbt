///|
/// A policy: a `name` and its `rules` (HCL or JSON) plus its `description`.
pub(all) struct ACLPolicy {
  id : String?
  name : String?
  description : String?
  rules : String?
  datacenter : String?
  ns : String?
  partition : String?
  hash : String?
}

///|
/// An `ACLPolicy` as its write body.
fn acl_policy_to_json(p : ACLPolicy) -> Json {
  let m = jobj()
  put_str(m, "ID", p.id)
  put_str(m, "Name", p.name)
  put_str(m, "Description", p.description)
  put_str(m, "Rules", p.rules)
  put_str(m, "Datacenter", p.datacenter)
  put_str(m, "Namespace", p.ns)
  put_str(m, "Partition", p.partition)
  @json.to_json(m)
}

///|
/// An `ACLPolicy` from its JSON object.
fn acl_policy_of(j : Json) -> ACLPolicy {
  let m = json_map(j)
  {
    id: jstr_opt(m, "ID"),
    name: jstr_opt(m, "Name"),
    description: jstr_opt(m, "Description"),
    rules: jstr_opt(m, "Rules"),
    datacenter: jstr_opt(m, "Datacenter"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    hash: jstr_opt(m, "Hash"),
  }
}

///|
/// Create a policy.
pub async fn ACL::policy_create(
  self : ACL,
  policy : ACLPolicy,
  options~ : WriteOptions = default_write_options,
) -> (ACLPolicy, WriteMeta) raise Refused {
  let body = @utf8.encode(@moonjson.dumps(acl_policy_to_json(policy)))
  let (json, meta) = self.client.do_put("/v1/acl/policy", body, options, [])
  (acl_policy_of(json), meta)
}

///|
/// Update a policy.
pub async fn ACL::policy_update(
  self : ACL,
  policy : ACLPolicy,
  options~ : WriteOptions = default_write_options,
) -> (ACLPolicy, WriteMeta) raise Refused {
  let id = match policy.id {
    Some(i) => i
    None => raise Refused::Param("acl.policy_update: policy.id is required")
  }
  let body = @utf8.encode(@moonjson.dumps(acl_policy_to_json(policy)))
  let (json, meta) = self.client.do_put(
    "/v1/acl/policy/" + url_encode(id),
    body,
    options,
    [],
  )
  (acl_policy_of(json), meta)
}

///|
/// Read a policy by id or name.
pub async fn ACL::policy_read(
  self : ACL,
  id : String,
  options~ : QueryOptions = default_query_options,
) -> (ACLPolicy, QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get(
    "/v1/acl/policy/" + url_encode(id),
    options,
    [],
  )
  (acl_policy_of(json), meta)
}

///|
/// List policies.
pub async fn ACL::policy_list(
  self : ACL,
  options~ : QueryOptions = default_query_options,
) -> (Array[ACLPolicy], QueryMeta) raise Refused {
  let (json, meta) = self.client.do_get("/v1/acl/policies", options, []) catch {
    Refused::NotFound => return ([], empty_query_meta())
    e => raise e
  }
  let out : Array[ACLPolicy] = []
  for item in json_array(json) {
    out.push(acl_policy_of(item))
  }
  (out, meta)
}

///|
/// Delete a policy by id or name.
pub async fn ACL::policy_delete(
  self : ACL,
  id : String,
  options~ : WriteOptions = default_write_options,
) -> WriteMeta raise Refused {
  let (_, meta) = self.client.do_delete(
    "/v1/acl/policy/" + url_encode(id),
    options,
    [],
  )
  meta
}
