///|
/// One upstream service exposed by an ingress gateway listener.
pub(all) struct IngressService {
  name : String
  hosts : Array[String]?
  ns : String?
  partition : String?
}

///|
/// One listener port on an ingress gateway.
pub(all) struct IngressListener {
  port : Int32
  protocol : String?
  services : Array[IngressService]?
}

///|
/// Ingress gateway configuration entry.
pub(all) struct IngressGatewayConfigEntry {
  name : String
  ns : String?
  partition : String?
  listeners : Array[IngressListener]?
}

///|
/// One service linked to a terminating gateway.
pub(all) struct LinkedService {
  name : String
  ca_file : String?
  cert_file : String?
  key_file : String?
  sni : String?
  ns : String?
}

///|
/// Terminating gateway configuration entry.
pub(all) struct TerminatingGatewayConfigEntry {
  name : String
  ns : String?
  partition : String?
  services : Array[LinkedService]?
}

///|
/// An `IngressGatewayConfigEntry` as a JSON object.
fn ingress_gateway_to_json(e : IngressGatewayConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("ingress-gateway")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  match e.listeners {
    Some(ls) => {
      let arr : Array[Json] = []
      for l in ls {
        let lm = jobj()
        lm["Port"] = @json.to_json(l.port)
        put_str(lm, "Protocol", l.protocol)
        match l.services {
          Some(svcs) => {
            let sarr : Array[Json] = []
            for s in svcs {
              let sm = jobj()
              put_str(sm, "Name", Some(s.name))
              put_str_array(sm, "Hosts", s.hosts)
              put_str(sm, "Namespace", s.ns)
              put_str(sm, "Partition", s.partition)
              sarr.push(@json.to_json(sm))
            }
            lm["Services"] = @json.to_json(sarr)
          }
          None => ()
        }
        arr.push(@json.to_json(lm))
      }
      m["Listeners"] = @json.to_json(arr)
    }
    None => ()
  }
  @json.to_json(m)
}

///|
/// An `IngressGatewayConfigEntry` from a JSON object.
fn ingress_gateway_of(m : Map[String, Json]) -> IngressGatewayConfigEntry {
  let listeners : Array[IngressListener] = []
  for item in jarray(m, "Listeners") {
    let lm = json_map(item)
    let services : Array[IngressService] = []
    for sitem in jarray(lm, "Services") {
      let sm = json_map(sitem)
      services.push({
        name: jstr(sm, "Name"),
        hosts: jstr_array_opt(sm, "Hosts"),
        ns: jstr_opt(sm, "Namespace"),
        partition: jstr_opt(sm, "Partition"),
      })
    }
    listeners.push({
      port: ji32(lm, "Port"),
      protocol: jstr_opt(lm, "Protocol"),
      services: if services.length() == 0 {
        None
      } else {
        Some(services)
      },
    })
  }
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    listeners: if listeners.length() == 0 {
      None
    } else {
      Some(listeners)
    },
  }
}

///|
/// A `TerminatingGatewayConfigEntry` as a JSON object.
fn terminating_gateway_to_json(e : TerminatingGatewayConfigEntry) -> Json {
  let m = jobj()
  m["Kind"] = @json.to_json("terminating-gateway")
  put_str(m, "Name", Some(e.name))
  put_str(m, "Namespace", e.ns)
  put_str(m, "Partition", e.partition)
  match e.services {
    Some(svcs) => {
      let arr : Array[Json] = []
      for s in svcs {
        let sm = jobj()
        put_str(sm, "Name", Some(s.name))
        put_str(sm, "CAFile", s.ca_file)
        put_str(sm, "CertFile", s.cert_file)
        put_str(sm, "KeyFile", s.key_file)
        put_str(sm, "SNI", s.sni)
        put_str(sm, "Namespace", s.ns)
        arr.push(@json.to_json(sm))
      }
      m["Services"] = @json.to_json(arr)
    }
    None => ()
  }
  @json.to_json(m)
}

///|
/// A `TerminatingGatewayConfigEntry` from a JSON object.
fn terminating_gateway_of(
  m : Map[String, Json],
) -> TerminatingGatewayConfigEntry {
  let services : Array[LinkedService] = []
  for item in jarray(m, "Services") {
    let sm = json_map(item)
    services.push({
      name: jstr(sm, "Name"),
      ca_file: jstr_opt(sm, "CAFile"),
      cert_file: jstr_opt(sm, "CertFile"),
      key_file: jstr_opt(sm, "KeyFile"),
      sni: jstr_opt(sm, "SNI"),
      ns: jstr_opt(sm, "Namespace"),
    })
  }
  {
    name: jstr(m, "Name"),
    ns: jstr_opt(m, "Namespace"),
    partition: jstr_opt(m, "Partition"),
    services: if services.length() == 0 {
      None
    } else {
      Some(services)
    },
  }
}
