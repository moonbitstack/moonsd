// Full-duplex auto-pipelining multiplexer (`MuxConn`) over a single Redis connection.
// Concurrent callers enqueue commands into a shared FIFO queue; a single writer/reader
// cycle coalesces all pending commands into one TCP write and dispatches replies strictly
// in FIFO order while peeling off out-of-band RESP3 `Push` frames.

///|
struct PendingCmd {
  args : Array[Bytes]
  mut reply : @resp.RespValue?
  mut error : @moonredis.RedisError?
  done : @async.Semaphore
}

///|
/// A multiplexed Redis connection implementing `@moonredis.RedisConn` with automatic
/// write coalescing across concurrent tasks.
pub struct MuxConn {
  conn : Connection
  queue : Array[PendingCmd]
  mut flushing : Bool
  mut closed : Bool
}

///|
/// Wrap an established `Connection` in an auto-pipelining `MuxConn`.
pub fn MuxConn::new(conn : Connection) -> MuxConn {
  { conn, queue: [], flushing: false, closed: false, }
}

///|
/// Open a new connection from `options` and wrap it in a `MuxConn`.
pub async fn MuxConn::connect(
  options : @moonredis.ClientOptions,
) -> MuxConn raise @moonredis.RedisError {
  MuxConn::new(Connection::connect(options))
}

///|
/// Drain all out-of-band RESP3 `Push` frames received on the underlying connection.
pub fn MuxConn::take_pushes(self : MuxConn) -> Array[@resp.RespValue] {
  self.conn.take_pushes()
}

///|
/// Close the underlying connection and wake all queued waiters with `Closed`.
pub fn MuxConn::close(self : MuxConn) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  self.conn.conn.close()
  let pending = self.queue.copy()
  self.queue.clear()
  for item in pending {
    item.error = Some(@moonredis.Closed)
    item.done.release()
  }
}

///|
/// Flush all currently queued commands in a single coalesced wire write and resolve
/// each waiter in FIFO order.
async fn MuxConn::flush_loop(self : MuxConn) -> Unit {
  while !self.closed && self.queue.length() > 0 {
    let batch = self.queue.copy()
    self.queue.clear()
    let cmds : Array[Array[Bytes]] = batch.map(item => item.args)
    try {
      let replies = self.conn.execute_all(cmds)
      for i, item in batch {
        if i < replies.length() {
          item.reply = Some(replies[i])
        } else {
          item.error = Some(
            @moonredis.Protocol("short multiplexed reply batch"),
          )
        }
        item.done.release()
      }
    } catch {
      err => {
        self.closed = true
        for item in batch {
          item.error = Some(err)
          item.done.release()
        }
        let rest = self.queue.copy()
        self.queue.clear()
        for item in rest {
          item.error = Some(err)
          item.done.release()
        }
      }
    }
  }
  self.flushing = false
}

///|
pub extend MuxConn with @moonredis.RedisConn::{execute, execute_all}

///|
pub impl @moonredis.RedisConn for MuxConn with fn execute(
  self,
  args : Array[Bytes],
) -> @resp.RespValue raise @moonredis.RedisError {
  if self.closed {
    raise @moonredis.Closed
  }
  let entry : PendingCmd = {
    args,
    reply: None,
    error: None,
    done: @async.Semaphore(1, initial_value=0),
  }
  self.queue.push(entry)
  if !self.flushing {
    self.flushing = true
    self.flush_loop() catch {
      _ => ()
    }
  } else {
    entry.done.acquire()
  }
  match entry.error {
    Some(err) => raise err
    None =>
      match entry.reply {
        Some(v) => v
        None => raise @moonredis.Closed
      }
  }
}

///|
pub impl @moonredis.RedisConn for MuxConn with fn execute_all(
  self,
  commands : Array[Array[Bytes]],
) -> Array[@resp.RespValue] raise @moonredis.RedisError {
  if self.closed {
    raise @moonredis.Closed
  }
  if commands.length() == 0 {
    return []
  }
  let entries : Array[PendingCmd] = []
  for args in commands {
    let entry : PendingCmd = {
      args,
      reply: None,
      error: None,
      done: @async.Semaphore(1, initial_value=0),
    }
    entries.push(entry)
    self.queue.push(entry)
  }
  if !self.flushing {
    self.flushing = true
    self.flush_loop() catch {
      _ => ()
    }
  } else {
    for entry in entries {
      entry.done.acquire()
    }
  }
  let out : Array[@resp.RespValue] = []
  for entry in entries {
    match entry.error {
      Some(err) => raise err
      None =>
        match entry.reply {
          Some(v) => out.push(v)
          None => raise @moonredis.Closed
        }
    }
  }
  out
}
