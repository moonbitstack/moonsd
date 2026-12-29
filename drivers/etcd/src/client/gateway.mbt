// The HTTP/JSON gateway transport: etcd's second address for the same services, on
// the same port. A call is a `POST` of one JSON message and a JSON reply; a stream is
// a `POST` whose reply keeps coming. The messages themselves — keys in base64, 64-bit
// integers as strings — are framed by the root package, so this file is HTTP and
// nothing else.

///|
/// etcd over its HTTP/JSON gateway. Built by `Client::connect_gateway`.
///
/// A unary call keeps its connection for the next one; the pool is what makes a
/// client shared by many tasks cheap. A stream owns its connection until it ends,
/// because the gateway streams one call per request — there is no duplex to multiplex
/// on.
pub struct GatewayTransport {
  targets : Array[(String, Int32)]
  idle : Array[HttpConn]
  mut next_endpoint : Int32
  mutex : @async.Mutex
  // What every connection dials with; `None` unless the configuration enables TLS.
  tls : @tls.Client?
  // The name a certificate has to carry, when the caller configured one.
  name : String?
}

///|
/// Note the endpoints. Nothing is dialled until the first call, so a member that is
/// down costs a retry rather than a failed `connect`.
fn GatewayTransport::connect(
  targets : Array[(String, Int32)],
  tls? : @tls.Client,
  name? : String,
) -> GatewayTransport {
  {
    targets,
    idle: [],
    next_endpoint: 0,
    mutex: @async.Mutex::Mutex(),
    tls,
    name,
  }
}

///|
/// The `i`-th endpoint, wrapping around.
fn GatewayTransport::endpoint_at(
  self : GatewayTransport,
  i : Int32,
) -> (String, Int32) {
  let n = self.targets.length()
  if n == 0 {
    ("127.0.0.1", 2379)
  } else {
    self.targets[i % n]
  }
}

///|
/// A connection to use, and whether it came from the pool — a pooled connection may
/// have been closed by the server while it sat idle, and a call that fails on one of
/// those has not reached etcd at all.
async fn GatewayTransport::checkout(
  self : GatewayTransport,
) -> (HttpConn, Bool) raise EtcdError {
  self.mutex.acquire()
  let idle = self.idle.pop()
  self.mutex.release()
  match idle {
    Some(conn) => (conn, true)
    None => {
      let endpoint = self.dial_target()
      (self.open(endpoint.0, endpoint.1), false)
    }
  }
}

///|
/// A fresh connection to one endpoint, with this transport's TLS settings.
async fn GatewayTransport::open(
  self : GatewayTransport,
  host : String,
  port : Int32,
) -> HttpConn raise EtcdError {
  HttpConn::open(host, port, tls?=self.tls, name?=self.name)
}

///|
/// The endpoint its turn has come to, for a connection that is not pooled.
fn GatewayTransport::dial_target(self : GatewayTransport) -> (String, Int32) {
  let endpoint = self.endpoint_at(self.next_endpoint)
  self.next_endpoint = self.next_endpoint + 1
  endpoint
}

///|
/// Give a working connection back, or drop a broken one.
async fn GatewayTransport::checkin(
  self : GatewayTransport,
  conn : HttpConn,
) -> Unit noraise {
  let room = if self.targets.length() > 0 { self.targets.length() } else { 1 }
  if conn.is_reusable() && self.idle.length() < room {
    self.mutex.acquire()
    self.idle.push(conn)
    self.mutex.release()
  } else {
    conn.close()
  }
}

///|
/// One request and one reply over a pooled connection: the JSON text of the reply, or
/// the error the gateway reported.
async fn GatewayTransport::exchange(
  self : GatewayTransport,
  call : @moonetcd.GatewayCall,
  body : Bytes,
  metadata : Array[@header.Header],
) -> String raise EtcdError {
  let (conn, reused) = self.checkout()
  let outcome : Result[String, EtcdError] = Ok(
    round_trip(conn, call, body, metadata),
  ) catch {
    error => Err(error)
  }
  match outcome {
    Ok(text) => {
      self.checkin(conn)
      text
    }
    Err(error) => {
      conn.close()
      // A pooled connection the server had already closed fails before the request
      // is read, so one retry on a fresh connection is safe and is the difference
      // between a client that idles and one that does not.
      guard reused else { raise error }
      let (fresh, _) = self.checkout()
      errdefer fresh.close()
      let retried = round_trip(fresh, call, body, metadata)
      self.checkin(fresh)
      retried
    }
  }
}

///|
/// Post one request and read its whole reply.
async fn round_trip(
  conn : HttpConn,
  call : @moonetcd.GatewayCall,
  body : Bytes,
  metadata : Array[@header.Header],
) -> String raise EtcdError {
  conn.post(
    call.path,
    @utf8.encode(
      call.encode_request(body) catch {
        err => raise @moonetcd.from_gateway_error(err)
      },
    ),
    metadata,
  )
  let head = conn.response_head()
  let reply = conn.body()
  let text = @utf8.decode_lossy(reply[:])
  if head.status >= 200 && head.status < 300 {
    text
  } else {
    raise @moonetcd.gateway_failure(text[:])
  }
}

///|
fn call_of(grpc_method : String) -> @moonetcd.GatewayCall raise EtcdError {
  match @moonetcd.gateway_call(grpc_method) {
    Some(call) => call
    None => raise refused(12, "the gateway has no such method: " + grpc_method)
  }
}

///|
impl Transport for GatewayTransport with fn unary(
  self : GatewayTransport,
  grpc_method : String,
  body : Bytes,
  metadata~ : Array[@header.Header],
  timeout? : Int32,
) -> Bytes raise EtcdError {
  let _ = timeout
  let call = call_of(grpc_method)
  let text = self.exchange(call, body, metadata)
  call.decode_reply(text[:]) catch {
    err => raise @moonetcd.from_gateway_error(err)
  }
}

///|
impl Transport for GatewayTransport with fn collect(
  self : GatewayTransport,
  grpc_method : String,
  body : Bytes,
  metadata~ : Array[@header.Header],
) -> Array[Bytes] raise EtcdError {
  let call = call_of(grpc_method)
  let text = self.exchange(call, body, metadata)
  let frames : Array[Bytes] = []
  for line in lines(text) {
    frames.push(
      call.decode_reply(line[:]) catch {
        err => raise @moonetcd.from_gateway_error(err)
      },
    )
  }
  frames
}

///|
impl Transport for GatewayTransport with fn watch(
  self : GatewayTransport,
  create : WatchCreateRequest,
  metadata~ : Array[@header.Header],
  group~ : @async.TaskGroup[Unit],
) -> &WatchStream raise EtcdError {
  let _ = group
  let call = call_of("/etcdserverpb.Watch/Watch")
  let stream : &WatchStream = GatewayWatchStream::open(
    self, call, create, metadata,
  )
  stream
}

///|
impl Transport for GatewayTransport with fn keep_alive(
  self : GatewayTransport,
  metadata~ : Array[@header.Header],
  group~ : @async.TaskGroup[Unit],
) -> &KeepAliveStream raise EtcdError {
  let _ = group
  let stream : &KeepAliveStream = GatewayKeepAliveStream::{
    transport: self,
    metadata,
    pending: [],
  }
  stream
}

///|
impl Transport for GatewayTransport with fn close(self : GatewayTransport) -> Unit {
  for conn in self.idle {
    conn.close()
  }
  self.idle.clear()
}

///|
/// The lines of a JSON body: the gateway separates the messages of a streamed reply
/// with a newline, and an unary reply is one line.
fn lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let bytes = @utf8.encode(text)
  let mut start = 0
  for i = 0; i <= bytes.length(); i = i + 1 {
    if i == bytes.length() || bytes[i].to_int() == 10 {
      if i > start {
        out.push(@utf8.decode_lossy(bytes[start:i]))
      }
      start = i + 1
    }
  }
  out
}
