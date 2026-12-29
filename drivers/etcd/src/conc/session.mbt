// Session: a lease that a group of keys share, with optional background renewal,
// expiration tracking, and scoped `with_session` cleanup.

///|
/// A lease-backed session. Create it with `Session::new`; attach keys to `lease_id()`,
/// and call `close` to revoke it.
pub struct Session {
  client : @client.Client
  lease_id : Int64
  ttl : Int64
  mut expired : Bool
}

///|
/// Grant a lease of `ttl` seconds.
pub async fn Session::new(
  client : @client.Client,
  ttl : Int64,
) -> Session raise @client.EtcdError {
  let resp = client.lease().grant(ttl)
  Session::{ client, lease_id: resp.id, ttl, expired: false, }
}

///|
/// Run `body` with a freshly granted session and revoke its lease on exit.
pub async fn[T] Session::with_session(
  client : @client.Client,
  ttl : Int64,
  body : async (Session) -> T,
) -> T {
  let session = Session::new(client, ttl)
  defer @async.protect_from_cancel(() => session.close() catch { _ => () })
  body(session)
}

///|
/// The lease id to attach keys to (via a Put's `lease` field).
pub fn Session::lease_id(self : Session) -> Int64 {
  self.lease_id
}

///|
/// The granted TTL, in seconds.
pub fn Session::ttl(self : Session) -> Int64 {
  self.ttl
}

///|
/// True once the session's lease has been revoked or reported expired by keep-alive.
pub fn Session::is_expired(self : Session) -> Bool {
  self.expired
}

///|
/// Mark this session expired locally (for example after observing lease loss).
pub fn Session::mark_expired(self : Session) -> Unit {
  self.expired = true
}

///|
/// Open a KeepAlive stream for this lease inside `@async.with_task_group`.
pub async fn Session::keep_alive(
  self : Session,
  g : @async.TaskGroup[Unit],
) -> @client.KeepAlive raise @client.EtcdError {
  let ka = self.client.lease().keep_alive(g)
  ka.keep_alive(self.lease_id)
  ka
}

///|
/// Drive keep-alive acknowledgements in the background until the session expires or
/// the stream closes. Marks `is_expired()` true when the server reports `ttl <= 0`.
pub async fn Session::keep_alive_bg(
  self : Session,
  g : @async.TaskGroup[Unit],
) -> Unit {
  let stream = self.keep_alive(g) catch {
    _ => {
      self.expired = true
      return
    }
  }
  defer stream.close()
  let interval_ms = {
    let third = self.ttl * 1000L / 3L
    if third < 500L {
      500
    } else {
      third.to_int()
    }
  }
  for ;; {
    if self.expired {
      return
    }
    match (stream.next() catch { _ => None }) {
      Some(ack) =>
        if ack.ttl <= 0L {
          self.expired = true
          return
        }
      None => {
        self.expired = true
        return
      }
    }
    @async.sleep(interval_ms)
    stream.keep_alive(self.lease_id) catch {
      _ => {
        self.expired = true
        return
      }
    }
  }
}

///|
/// Revoke the lease — deleting every key attached to it.
pub async fn Session::close(self : Session) -> Unit raise @client.EtcdError {
  self.expired = true
  let _ = self.client.lease().revoke(self.lease_id)
}
