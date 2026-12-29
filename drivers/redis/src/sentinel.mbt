// Sentinel routing. Redis Sentinel monitors masters and promotes a replica on failure; a
// client asks a sentinel for the current master address rather than hard-coding it. These
// are the resolution pieces, tested against fakes; the resolved `host:port` is then dialed
// as an ordinary client (see the socket package).

///|
/// `SENTINEL ...`: send a raw sentinel sub-command (the sub-command name is the first
/// `args` element), returning the reply.
pub async fn Client::sentinel(
  self : Client,
  args : Array[String],
) -> @resp.RespValue raise RedisError {
  let cmd : Array[Bytes] = [b"SENTINEL"]
  for a in args {
    cmd.push(arg_string(a))
  }
  self.command(cmd)
}

///|
/// `SENTINEL GET-MASTER-ADDR-BY-NAME name`: the current master's `(host, port)` for the
/// monitored master `name`, or `None` if the sentinel does not know it.
pub async fn Client::sentinel_get_master_addr_by_name(
  self : Client,
  name : String,
) -> (String, Int32)? raise RedisError {
  let reply = self.command([
    b"SENTINEL",
    b"GET-MASTER-ADDR-BY-NAME",
    arg_string(name),
  ])
  match reply {
    @resp.Array(items) => {
      guard items.length() >= 2 else { return None }
      let host = @utf8.decode_lossy(expect_bytes(items[0]).unwrap())
      let port = expect_number(items[1]).to_int()
      Some((host, port))
    }
    _ => None
  }
}

///|
/// A client that resolves a master address through a list of sentinel connections, trying
/// each in turn until one answers.
pub struct SentinelClient {
  sentinels : Array[&RedisConn]
}

///|
/// A sentinel client over `sentinels` (connection to each sentinel node).
pub fn SentinelClient::new(sentinels : Array[&RedisConn]) -> SentinelClient {
  { sentinels, }
}

///|
/// Resolve the master address for `name`, querying sentinels in order; the first answer
/// wins. Returns the `host:port` string to dial.
pub async fn SentinelClient::resolve(
  self : SentinelClient,
  name : String,
) -> String raise RedisError {
  for s in self.sentinels {
    let client = Client::new(s)
    match client.sentinel_get_master_addr_by_name(name) {
      Some((host, port)) => return host + ":" + port.to_string()
      None => ()
    }
  }
  raise Connection("no sentinel resolved master for " + name)
}

///|
/// A parsed `+switch-master` event emitted by Redis Sentinel when a failover promotes a
/// new primary: `<master-name> <old-ip> <old-port> <new-ip> <new-port>`.
#derive(Eq, Debug)
pub(all) struct SwitchMaster {
  name : String
  old_addr : String
  new_addr : String
}

///|
/// Parse a Sentinel `+switch-master` pub/sub payload into a `SwitchMaster` record, or
/// `None` if the payload is malformed.
pub fn parse_switch_master(payload : String) -> SwitchMaster? {
  let parts : Array[String] = []
  for view in payload.split(" ") {
    let s = view.to_owned()
    if s != "" {
      parts.push(s)
    }
  }
  guard parts.length() >= 5 else { return None }
  let old_port = @string.parse_int(parts[2]) catch { _ => return None }
  let new_port = @string.parse_int(parts[4]) catch { _ => return None }
  Some({
    name: parts[0],
    old_addr: parts[1] + ":" + old_port.to_string(),
    new_addr: parts[3] + ":" + new_port.to_string(),
  })
}

///|
/// Verify via `ROLE` that `conn` is currently acting as a Redis `master` (defending
/// against split-brain writes to a demoted primary after failover).
pub async fn verify_master_role(conn : &RedisConn) -> Bool raise RedisError {
  let reply = conn.execute([b"ROLE"])
  match reply {
    @resp.Array(items) => {
      guard items.length() >= 1 else { return false }
      expect_string_value(items[0]) == "master"
    }
    _ => false
  }
}

///|
/// High-availability Sentinel master tracker that maintains the active primary address,
/// reacts to `+switch-master` events, and verifies `ROLE == master` on newly dialed
/// connections before routing writes.
pub struct SentinelMaster {
  name : String
  sentinel : SentinelClient
  mut current : String?
}

///|
/// Create a tracker for monitored primary `name` backed by `sentinel`.
pub fn SentinelMaster::new(
  name : String,
  sentinel : SentinelClient,
) -> SentinelMaster {
  { name, sentinel, current: None, }
}

///|
/// Return the cached primary address, if resolved.
pub fn SentinelMaster::current_addr(self : SentinelMaster) -> String? {
  self.current
}

///|
/// Resolve the active primary from sentinels and update `current`.
pub async fn SentinelMaster::refresh(
  self : SentinelMaster,
) -> String raise RedisError {
  let addr = self.sentinel.resolve(self.name)
  self.current = Some(addr)
  addr
}

///|
/// Apply a `+switch-master` message if it matches this tracker's `name`. Returns `true`
/// when the active primary address changed.
pub fn SentinelMaster::apply_switch(
  self : SentinelMaster,
  payload : String,
) -> Bool {
  match parse_switch_master(payload) {
    Some(ev) =>
      if ev.name == self.name {
        let changed = self.current != Some(ev.new_addr)
        self.current = Some(ev.new_addr)
        changed
      } else {
        false
      }
    None => false
  }
}

///|
/// Resolve the primary address, dial it with `dial`, and verify `ROLE == master`.
pub async fn SentinelMaster::connect_master(
  self : SentinelMaster,
  dial : async (String) -> &RedisConn raise RedisError,
) -> &RedisConn raise RedisError {
  let addr = self.refresh()
  let conn = dial(addr)
  if !verify_master_role(conn) {
    raise Connection("sentinel node " + addr + " is not master")
  }
  conn
}
