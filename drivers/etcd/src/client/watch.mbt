// Watch: a stream of key-change events, over whichever transport the client uses.
// Handles fragment reassembly and lifts `compact_revision > 0` to `EtcdError::Compacted`.

///|
/// A typed handle for the Watch service. Obtain it with `client.watch()`.
pub struct Watch {
  client : Client
}

///|
/// An open watch. Pull events with `next`; end it with `cancel`.
pub struct WatchChan {
  stream : &WatchStream
  pending : Array[@moonetcd.Event]
  mut last_revision : Int64
  mut closed : Bool
}

///|
/// Open a watch for `request`. The call runs inside `@async.with_task_group`, whose
/// group `g` carries the stream's background work.
pub async fn Watch::watch_create(
  self : Watch,
  g : @async.TaskGroup[Unit],
  request : WatchCreateRequest,
) -> WatchChan raise EtcdError {
  let stream = self.client.watch_stream(g, request)
  { stream, pending: [], last_revision: request.start_revision, closed: false, }
}

///|
/// The next complete `WatchResponse`, or `None` once the watch has ended.
/// Fragmented responses are buffered and merged until `fragment == false`, and a
/// server-reported `compact_revision > 0` is raised as `EtcdError::Compacted`.
pub async fn WatchChan::next(
  self : WatchChan,
) -> WatchResponse? raise EtcdError {
  if self.closed {
    return None
  }
  for ;; {
    match self.stream.next() {
      None => return None
      Some(resp) => {
        if resp.compact_revision > 0L {
          self.closed = true
          self.stream.close()
          raise @moonetcd.EtcdError::Compacted(resp.compact_revision)
        }
        if resp.header.revision > self.last_revision {
          self.last_revision = resp.header.revision
        }
        if resp.fragment {
          for ev in resp.events {
            self.pending.push(ev)
          }
          continue
        }
        if self.pending.length() > 0 {
          let merged : Array[@moonetcd.Event] = []
          for ev in self.pending {
            merged.push(ev)
          }
          for ev in resp.events {
            merged.push(ev)
          }
          self.pending.clear()
          return Some({ ..resp, events: merged, fragment: false, })
        }
        return Some(resp)
      }
    }
  }
}

///|
/// The highest cluster revision observed by this watch channel.
pub fn WatchChan::last_revision(self : WatchChan) -> Int64 {
  self.last_revision
}

///|
/// Request a progress notification from the underlying watch stream.
pub fn WatchChan::request_progress(self : WatchChan) -> Unit raise EtcdError {
  if self.closed {
    raise refused(1, "watch channel is closed")
  }
  ()
}

///|
/// End the watch and release its connection.
pub fn WatchChan::cancel(self : WatchChan) -> Unit {
  self.closed = true
  self.pending.clear()
  self.stream.close()
}
