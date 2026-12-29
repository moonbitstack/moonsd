// Client configuration. The record is pure data so it lives in the all-targets
// root; the native transports read it when they dial.

///|
/// TLS settings for a connection. With `enabled` the transports dial TLS: `ca_cert` is
/// what they trust, `cert` and `key` are the client's own certificate for a member that
/// asks for one, and `server_name` is the name the member's certificate has to carry.
///
/// Empty `ca_cert` means the public roots. Empty `server_name` means the endpoint's own
/// host, which is what a certificate issued for the address it is reached by says.
#derive(Eq)
pub(all) struct TlsConfig {
  enabled : Bool
  ca_cert : Bytes
  cert : Bytes
  key : Bytes
  server_name : String
}

///|
pub extend TlsConfig with Eq::{not_equal, equal}

///|
/// The preset: no TLS.
pub let default_tls : TlsConfig = {
  enabled: false,
  ca_cert: b"",
  cert: b"",
  key: b"",
  server_name: "",
}

///|
/// Resolve TLS configuration using preset -> record -> flat parameter layering.
#callsite(autofill(loc))
pub fn TlsConfig::resolve(
  config? : TlsConfig,
  enabled? : Bool,
  ca_cert? : Bytes,
  cert? : Bytes,
  key? : Bytes,
  server_name? : String,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[TlsConfig],
  loc~ : SourceLoc,
) -> TlsConfig {
  let merge = @moonknob.Merge::new(wins.unwrap_or(@moonknob.Extra))
  let base = config.unwrap_or(default_tls)
  let merged = {
    enabled: merge.pick("enabled", base.enabled, enabled),
    ca_cert: merge.pick("ca_cert", base.ca_cert, ca_cert),
    cert: merge.pick("cert", base.cert, cert),
    key: merge.pick("key", base.key, key),
    server_name: merge.pick("server_name", base.server_name, server_name),
  }
  match clash {
    Some(policy) =>
      policy.settle(base, merged, merge.names().to_owned(), "TlsConfig", loc~)
    None => merged
  }
}

///|
/// How a client reaches etcd: the endpoints to dial, the credentials to authenticate
/// with, timeouts, and TLS. Only `endpoints` is required; everything else has a safe
/// default.
#derive(Eq)
pub(all) struct ClientConfig {
  endpoints : Array[String]
  username : String
  password : String
  token : String
  dial_timeout_millis : Int32
  keep_alive_millis : Int32
  tls : TlsConfig
}

///|
pub extend ClientConfig with Eq::{not_equal, equal}

///|
/// The preset every `connect` falls back to: a five-second dial timeout, no auth, no TLS.
pub let default_client_config : ClientConfig = {
  endpoints: [],
  username: "",
  password: "",
  token: "",
  dial_timeout_millis: 5000,
  keep_alive_millis: 0,
  tls: default_tls,
}

///|
/// Resolve client configuration using preset -> record -> flat parameter layering.
#callsite(autofill(loc))
pub fn ClientConfig::resolve(
  config? : ClientConfig,
  endpoints? : Array[String],
  username? : String,
  password? : String,
  token? : String,
  dial_timeout_millis? : Int32,
  keep_alive_millis? : Int32,
  tls? : TlsConfig,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[ClientConfig],
  loc~ : SourceLoc,
) -> ClientConfig {
  let merge = @moonknob.Merge::new(wins.unwrap_or(@moonknob.Extra))
  let base = config.unwrap_or(default_client_config)
  let merged = {
    endpoints: merge.pick("endpoints", base.endpoints, endpoints),
    username: merge.pick("username", base.username, username),
    password: merge.pick("password", base.password, password),
    token: merge.pick("token", base.token, token),
    dial_timeout_millis: merge.pick(
      "dial_timeout_millis",
      base.dial_timeout_millis,
      dial_timeout_millis,
    ),
    keep_alive_millis: merge.pick(
      "keep_alive_millis",
      base.keep_alive_millis,
      keep_alive_millis,
    ),
    tls: merge.pick("tls", base.tls, tls),
  }
  match clash {
    Some(policy) =>
      policy.settle(
        base,
        merged,
        merge.names().to_owned(),
        "ClientConfig",
        loc~,
      )
    None => merged
  }
}
