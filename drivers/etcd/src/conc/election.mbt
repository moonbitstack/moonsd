// Election: leader election over v3election plus a live `observe` stream that
// follows the election key's prefix in revision order.

///|
/// A client-side election for `name`. Create it with `Election::new`, then
/// `campaign`, `proclaim`, `current_leader`, `observe`, and `resign`.
pub struct Election {
  client : @client.Client
  lease_id : Int64
  name : Bytes
  mut leader : @moonetcd.LeaderKey
}

///|
/// Build an election over `name`, campaigning on `session`'s lease.
pub fn Election::new(
  client : @client.Client,
  session : Session,
  name : Bytes,
) -> Election {
  Election::{
    client,
    lease_id: session.lease_id(),
    name,
    leader: @moonetcd.LeaderKey::empty(),
  }
}

///|
/// Campaign for leadership carrying `value`; blocks until `name` is won (or the lease
/// dies), then records the resulting leader key.
pub async fn Election::campaign(
  self : Election,
  value : Bytes,
) -> Unit raise @client.EtcdError {
  let resp = self.client.election().campaign(self.name, value, self.lease_id)
  self.leader = resp.leader
}

///|
/// Proclaim `value` as the current leader's.
pub async fn Election::proclaim(
  self : Election,
  value : Bytes,
) -> Unit raise @client.EtcdError {
  let _ = self.client.election().proclaim(self.leader, value)
}

///|
/// The current leader's key-value of the election.
pub async fn Election::current_leader(
  self : Election,
) -> @moonetcd.KeyValue raise @client.EtcdError {
  let resp = self.client.election().leader(self.name)
  resp.kv
}

///|
/// Observe leader proclamations and leadership changes in revision order, invoking
/// `on_leader` for each update until the watch closes or `on_leader` returns `false`.
pub async fn Election::observe(
  self : Election,
  g : @async.TaskGroup[Unit],
  on_leader : async (@moonetcd.KeyValue) -> Bool,
) -> Unit {
  let (key, range_end) = @moonetcd.prefix_range(self.name)
  let initial = self.client
    .kv()
    .range(@moonetcd.RangeRequest::{
      ..@moonetcd.RangeRequest::empty(),
      key,
      range_end,
      sort_order: @moonetcd.SortOrder::Ascend,
      sort_target: @moonetcd.SortTarget::Create,
      limit: 1L,
    })
  let mut watch_rev = initial.header.revision + 1L
  if initial.kvs.length() > 0 {
    let keep = on_leader(initial.kvs[0])
    if !keep {
      return
    }
  }
  let req = @moonetcd.WatchCreateRequest::{
    ..@moonetcd.WatchCreateRequest::empty(),
    key,
    range_end,
    start_revision: watch_rev,
  }
  let chan = self.client.watch().watch_create(g, req)
  defer chan.cancel()
  for ;; {
    match chan.next() {
      None => return
      Some(resp) => {
        if resp.header.revision >= watch_rev {
          watch_rev = resp.header.revision + 1L
        }
        for ev in resp.events {
          if ev.event_type == @moonetcd.EventType::Put {
            if !on_leader(ev.kv) {
              return
            }
          } else {
            // Leader key deleted (resigned or expired): report next oldest contender.
            let next = self.client
              .kv()
              .range(@moonetcd.RangeRequest::{
                ..@moonetcd.RangeRequest::empty(),
                key,
                range_end,
                sort_order: @moonetcd.SortOrder::Ascend,
                sort_target: @moonetcd.SortTarget::Create,
                limit: 1L,
              })
            if next.kvs.length() > 0 {
              if !on_leader(next.kvs[0]) {
                return
              }
            }
          }
        }
      }
    }
  }
}

///|
/// Resign the leadership.
pub async fn Election::resign(self : Election) -> Unit raise @client.EtcdError {
  let _ = self.client.election().resign(self.leader)
}
