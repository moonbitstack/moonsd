///|
/// Layer-7 routing rules for a service.
pub(all) struct ServiceRouterConfigEntry {
  name : String
  ns : String?
  partition : String?
  routes : Array[ServiceRoute]?
}

///|
/// One routing match/rewrite rule.
pub(all) struct ServiceRoute {
  matcher : ServiceRouteMatch?
  destination : ServiceRouteDestination?
}

///|
/// The match half of a route.
pub(all) struct ServiceRouteMatch {
  http : ServiceRouteHTTPMatch?
}

///|
/// HTTP match fields.
pub(all) struct ServiceRouteHTTPMatch {
  path : String?
  prefix : String?
  regex : String?
}

///|
/// The destination half of a route.
pub(all) struct ServiceRouteDestination {
  service : String?
  ns : String?
}

///|
/// Weighted traffic split for a service.
pub(all) struct ServiceSplitterConfigEntry {
  name : String
  ns : String?
  partition : String?
  splits : Array[ServiceSplit]?
}

///|
/// One weighted destination in a split.
pub(all) struct ServiceSplit {
  weight : Double
  service : String?
  ns : String?
}

///|
/// How a service resolves to healthy instances, with failover.
pub(all) struct ServiceResolverConfigEntry {
  name : String
  ns : String?
  partition : String?
  datacenter : String?
  service : String?
  failover : QueryDatacenterOptions?
  redirect : String?
}

///|
/// A `ServiceRouteHTTPMatch` as a JSON object.
fn route_http_match_to_json(h : ServiceRouteHTTPMatch) -> Json {
  let m = jobj()
  put_str(m, "PathExact", h.path)
  put_str(m, "PathPrefix", h.prefix)
  put_str(m, "PathRegex", h.regex)
  @json.to_json(m)
}

///|
/// A `ServiceRouteHTTPMatch` from a JSON object.
fn route_http_match_of(j : Json) -> ServiceRouteHTTPMatch {
  let m = json_map(j)
  {
    path: jstr_opt(m, "PathExact"),
    prefix: jstr_opt(m, "PathPrefix"),
    regex: jstr_opt(m, "PathRegex"),
  }
}

///|
/// A `ServiceRouteDestination` as a JSON object.
fn route_destination_to_json(d : ServiceRouteDestination) -> Json {
  let m = jobj()
  put_str(m, "Service", d.service)
  put_str(m, "Namespace", d.ns)
  @json.to_json(m)
}

///|
/// A `ServiceRouteDestination` from a JSON object.
fn route_destination_of(j : Json) -> ServiceRouteDestination {
  let m = json_map(j)
  { service: jstr_opt(m, "Service"), ns: jstr_opt(m, "Namespace"), }
}

///|
/// A `ServiceRoute` as a JSON object.
fn route_to_json(r : ServiceRoute) -> Json {
  let m = jobj()
  match r.matcher {
    Some(mt) => {
      let mm = jobj()
      match mt.http {
        Some(h) => mm["HTTP"] = route_http_match_to_json(h)
        None => ()
      }
      m["Match"] = @json.to_json(mm)
    }
    None => ()
  }
  match r.destination {
    Some(d) => m["Destination"] = route_destination_to_json(d)
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `ServiceRoute` from a JSON object.
fn route_of(j : Json) -> ServiceRoute {
  let m = json_map(j)
  let matcher = match m.get("Match") {
    Some(mt) =>
      if mt is Object(mm) {
        Some({
          http: match mm.get("HTTP") {
            Some(h) =>
              if h is Object(_) {
                Some(route_http_match_of(h))
              } else {
                None
              }
            None => None
          },
        })
      } else {
        None
      }
    None => None
  }
  let destination = match m.get("Destination") {
    Some(d) => if d is Object(_) { Some(route_destination_of(d)) } else { None }
    None => None
  }
  { matcher, destination, }
}

///|
/// A `ServiceRouterConfigEntry` as a JSON object.
fn router_entry_to_json(e : ServiceRouterConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("service-router")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  match e.routes {
    Some(rs) => {
      let arr : Array[Json] = []
      for r in rs {
        arr.push(route_to_json(r))
      }
      m["Routes"] = @json.to_json(arr)
    }
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `ServiceRouterConfigEntry` from a JSON object.
fn router_entry_of(m : Map[String, Json]) -> ServiceRouterConfigEntry {
  let routes : Array[ServiceRoute] = []
  for item in jarray(m, "Routes") {
    routes.push(route_of(item))
  }
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    routes: if routes.length() == 0 {
      None
    } else {
      Some(routes)
    },
  }
}

///|
/// A `ServiceSplitterConfigEntry` as a JSON object.
fn splitter_entry_to_json(e : ServiceSplitterConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("service-splitter")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  match e.splits {
    Some(sp) => {
      let arr : Array[Json] = []
      for s in sp {
        let sm = jobj()
        sm["Weight"] = @json.to_json(s.weight)
        put_str(sm, "Service", s.service)
        put_str(sm, "Namespace", s.ns)
        arr.push(@json.to_json(sm))
      }
      m["Splits"] = @json.to_json(arr)
    }
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `ServiceSplitterConfigEntry` from a JSON object.
fn splitter_entry_of(m : Map[String, Json]) -> ServiceSplitterConfigEntry {
  let splits : Array[ServiceSplit] = []
  for item in jarray(m, "Splits") {
    let sm = json_map(item)
    splits.push({
      weight: match jdouble_opt(sm, "Weight") {
        Some(d) => d
        None => 0.0
      },
      service: jstr_opt(sm, "Service"),
      ns: jstr_opt(sm, "Namespace"),
    })
  }
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    splits: if splits.length() == 0 {
      None
    } else {
      Some(splits)
    },
  }
}

///|
/// A `ServiceResolverConfigEntry` as a JSON object.
fn resolver_entry_to_json(e : ServiceResolverConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("service-resolver")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  put_str(m, "Datacenter", e.datacenter)
  put_str(m, "Service", e.service)
  put_str(m, "Redirect", e.redirect)
  match e.failover {
    Some(f) => m["Failover"] = query_datacenter_options_to_json(f)
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `ServiceResolverConfigEntry` from a JSON object.
fn resolver_entry_of(m : Map[String, Json]) -> ServiceResolverConfigEntry {
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    datacenter: jstr_opt(m, "Datacenter"),
    service: jstr_opt(m, "Service"),
    failover: match m.get("Failover") {
      Some(f) =>
        if f is Object(_) {
          Some(query_datacenter_options_of(f))
        } else {
          None
        }
      None => None
    },
    redirect: jstr_opt(m, "Redirect"),
  }
}
