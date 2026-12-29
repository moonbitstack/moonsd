// Gateway streaming adapters: watch and lease keep-alive over HTTP/JSON.

///|
/// One watch over the gateway. Each event arrives as a line of a streamed reply; a
/// stream the server ends is re-opened from just past the last revision seen, so a
/// watched key is not missed because a connection went away.
pub struct GatewayWatchStream {
  transport : GatewayTransport
  call : @moonetcd.GatewayCall
  metadata : Array[@header.Header]
  mut conn : HttpConn
  mut create : WatchCreateRequest
  mut last_revision : Int64
  mut pending : Bytes
  mut reconnects : Int32
  mut closed : Bool
}

///|
async fn GatewayWatchStream::open(
  transport : GatewayTransport,
  call : @moonetcd.GatewayCall,
  create : WatchCreateRequest,
  metadata : Array[@header.Header],
) -> GatewayWatchStream raise EtcdError {
  let endpoint = transport.dial_target()
  let conn = transport.open(endpoint.0, endpoint.1)
  let stream = {
    transport,
    call,
    metadata,
    conn,
    create,
    last_revision: create.start_revision,
    pending: b"",
    reconnects: 0,
    closed: false,
  }
  stream.start()
  stream
}

///|
/// Send the create request and read the reply head, so a refused watch fails at the
/// call rather than at the first event.
async fn GatewayWatchStream::start(
  self : GatewayWatchStream,
) -> Unit raise EtcdError {
  let request = @moonetcd.WatchRequest::CreateRequest(self.create)
  self.conn.post(
    self.call.path,
    @utf8.encode(
      self.call.encode_request(request.encode()) catch {
        err => raise @moonetcd.from_gateway_error(err)
      },
    ),
    self.metadata,
  )
  let head = self.conn.response_head()
  if head.status < 200 || head.status >= 300 {
    let body = self.conn.body()
    raise @moonetcd.gateway_failure(@utf8.decode_lossy(body[:])[:])
  }
}

///|
/// Take one whole line out of what has arrived, if there is one.
fn GatewayWatchStream::take_line(self : GatewayWatchStream) -> String? {
  let bytes = self.pending
  for i = 0; i < bytes.length(); i = i + 1 {
    if bytes[i].to_int() == 10 {
      let line = @utf8.decode_lossy(bytes[:i])
      self.pending = bytes[i + 1:].to_owned()
      if line != "" {
        return Some(line)
      }
      return self.take_line()
    }
  }
  None
}

///|
impl WatchStream for GatewayWatchStream with fn next(self : GatewayWatchStream) -> WatchResponse? raise EtcdError {
  for ;; {
    if self.closed {
      return None
    }
    match self.take_line() {
      Some(line) => {
        let response = WatchResponse::decode(
          self.call.decode_reply(line[:]) catch {
            err => raise @moonetcd.from_gateway_error(err)
          },
        ) catch {
          _ => raise refused(13, "decode WatchResponse failed")
        }
        if response.header.revision > self.last_revision {
          self.last_revision = response.header.revision
        }
        return Some(response)
      }
      None =>
        match self.conn.next_event() {
          Data(data) => self.pending = append(self.pending, data)
          End(_) | Closed =>
            if !self.reconnect() {
              self.closed = true
              return None
            }
          _ => ()
        }
    }
  }
}

///|
/// Re-open the stream from just past the last revision seen, bounded so a cluster
/// that is down for good does not spin here.
async fn GatewayWatchStream::reconnect(
  self : GatewayWatchStream,
) -> Bool raise EtcdError {
  if self.reconnects >= 3 {
    return false
  }
  self.reconnects = self.reconnects + 1
  self.conn.close()
  let endpoint = self.transport.dial_target()
  self.conn = self.transport.open(endpoint.0, endpoint.1)
  self.pending = b""
  let from = if self.last_revision > 0 { self.last_revision + 1 } else { 0 }
  self.create = { ..self.create, start_revision: from, }
  self.start()
  true
}

///|
impl WatchStream for GatewayWatchStream with fn close(self : GatewayWatchStream) -> Unit {
  self.closed = true
  // Ending the request is how the gateway cancels the watch: it owns the stream.
  self.conn.close()
}

///|
/// Two byte strings one after the other.
fn append(first : Bytes, second : Bytes) -> Bytes {
  let buffer = @buffer.Buffer()
  buffer.write_bytesview(first)
  buffer.write_bytesview(second)
  buffer.to_bytes()
}

///|
/// A keep-alive session over the gateway. The gateway answers one request with one
/// acknowledgement and ends the reply, so each tick is its own exchange; `next`
/// returns what the last tick was told. That is fewer round trips than a stream only
/// when a client holds one lease, and it is the only shape the gateway offers.
pub struct GatewayKeepAliveStream {
  transport : GatewayTransport
  metadata : Array[@header.Header]
  pending : Array[LeaseKeepAliveResponse]
}

///|
impl KeepAliveStream for GatewayKeepAliveStream with fn keep_alive(
  self : GatewayKeepAliveStream,
  id : Int64,
) -> Unit raise EtcdError {
  let call = call_of("/etcdserverpb.Lease/LeaseKeepAlive")
  let request = @moonetcd.LeaseKeepAliveRequest::{ id, }
  let text = self.transport.exchange(call, request.encode(), self.metadata)
  for line in lines(text) {
    self.pending.push(
      LeaseKeepAliveResponse::decode(
        call.decode_reply(line[:]) catch {
          err => raise @moonetcd.from_gateway_error(err)
        },
      ) catch {
        _ => raise refused(13, "decode KeepAliveResponse failed")
      },
    )
  }
}

///|
impl KeepAliveStream for GatewayKeepAliveStream with fn next(
  self : GatewayKeepAliveStream,
) -> LeaseKeepAliveResponse? raise EtcdError {
  if self.pending.length() == 0 {
    return None
  }
  Some(self.pending.remove(0))
}

///|
impl KeepAliveStream for GatewayKeepAliveStream with fn close(
  self : GatewayKeepAliveStream,
) -> Unit {
  self.pending.clear()
}
