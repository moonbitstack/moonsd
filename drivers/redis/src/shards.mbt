// Redis Cluster `CLUSTER SHARDS`, read-from-replica routing policy, and cross-slot
// multi-key scatter-gather helpers.

///|
/// Where a cluster read command may be routed.
#derive(Eq, Debug)
pub(all) enum ReadPolicy {
  /// Always route to the shard's primary node.
  Primary
  /// Prefer a healthy replica when available, falling back to the primary.
  PreferReplica
  /// Pick a replica round-robin/indexed by slot, falling back to the primary.
  RandomReplica
}

///|
/// A single shard entry decoded from `CLUSTER SHARDS`: its slot ranges, primary address,
/// and replica addresses.
#derive(Eq, Debug)
pub(all) struct ClusterShard {
  ranges : Array[(Int32, Int32)]
  primary : String
  replicas : Array[String]
}

///|
/// `CLUSTER SHARDS`: ask the server for the modern RESP3/RESP2 shard topology.
pub async fn Client::cluster_shards(
  self : Client,
) -> Array[ClusterShard] raise RedisError {
  decode_cluster_shards(self.command([b"CLUSTER", b"SHARDS"]))
}

///|
/// Decode a `CLUSTER SHARDS` reply (RESP2 alternating arrays or RESP3 maps) into typed
/// `ClusterShard` entries.
pub fn decode_cluster_shards(
  reply : @resp.RespValue,
) -> Array[ClusterShard] raise RedisError {
  let entries = expect_array(reply)
  let shards : Array[ClusterShard] = []
  for entry in entries {
    let pairs = expect_kv_pairs(entry)
    let mut ranges : Array[(Int32, Int32)] = []
    let mut primary = ""
    let replicas : Array[String] = []
    for pair in pairs {
      let (k, v) = pair
      match k {
        "slots" => {
          let flat = expect_array(v)
          let parsed : Array[(Int32, Int32)] = []
          for i = 0; i + 1 < flat.length(); i = i + 2 {
            parsed.push(
              (
                expect_int64(flat[i]).to_int(),
                expect_int64(flat[i + 1]).to_int(),
              ),
            )
          }
          ranges = parsed
        }
        "nodes" => {
          let nodes = expect_array(v)
          for node in nodes {
            let np = expect_kv_pairs(node)
            let mut host = ""
            let mut port : Int32 = 0
            let mut role = ""
            let mut health = "online"
            for item in np {
              match item.0 {
                "ip" | "hostname" =>
                  if host == "" {
                    host = expect_string_value(item.1)
                  }
                "endpoint" => {
                  let ep = expect_string_value(item.1)
                  if ep != "" {
                    host = ep
                  }
                }
                "port" => port = expect_int64(item.1).to_int()
                "role" => role = expect_string_value(item.1)
                "health" => health = expect_string_value(item.1)
                _ => ()
              }
            }
            if host != "" && port > 0 && health != "fail" {
              let addr = host + ":" + port.to_string()
              if role == "master" {
                primary = addr
              } else if role == "replica" || role == "slave" {
                replicas.push(addr)
              }
            }
          }
        }
        _ => ()
      }
    }
    if primary != "" && ranges.length() > 0 {
      shards.push({ ranges, primary, replicas, })
    }
  }
  shards
}

///|
/// Convert decoded `ClusterShard` entries into a `ClusterTopology` mapping each slot
/// range to its primary node.
pub fn ClusterTopology::from_shards(
  shards : Array[ClusterShard],
) -> ClusterTopology {
  let slots : Array[ClusterSlot] = []
  for shard in shards {
    for r in shard.ranges {
      slots.push(ClusterSlot::new(r.0, r.1, shard.primary))
    }
  }
  ClusterTopology::new(slots)
}

///|
/// Pick the target node address for `slot` from `shards` according to `policy`.
pub fn pick_shard_node(
  shards : Array[ClusterShard],
  slot : Int32,
  policy : ReadPolicy,
  seed~ : Int32 = 0,
) -> String? {
  for shard in shards {
    for r in shard.ranges {
      if slot >= r.0 && slot <= r.1 {
        return match policy {
          Primary => Some(shard.primary)
          PreferReplica =>
            if shard.replicas.length() > 0 {
              Some(shard.replicas[0])
            } else {
              Some(shard.primary)
            }
          RandomReplica =>
            if shard.replicas.length() > 0 {
              let idx = (slot + seed).abs() % shard.replicas.length()
              Some(shard.replicas[idx])
            } else {
              Some(shard.primary)
            }
        }
      }
    }
  }
  None
}

///|
/// Execute a cross-slot `MGET` by grouping keys by their hash slot, dispatching one
/// command per slot, and reassembling values in the caller's original key order.
pub async fn ClusterClient::mget_all(
  self : ClusterClient,
  keys : Array[String],
) -> Array[Bytes?] raise RedisError {
  if keys.length() == 0 {
    return []
  }
  let out : Array[Bytes?] = Array::make(keys.length(), None)
  let groups : Map[Int32, Array[(Int32, String)]] = Map([])
  for i, key in keys {
    let slot = hash_slot(key)
    match groups.get(slot) {
      Some(bucket) => bucket.push((i, key))
      None => groups[slot] = [(i, key)]
    }
  }
  for _, bucket in groups {
    let args : Array[Bytes] = [b"MGET"]
    for pair in bucket {
      args.push(arg_string(pair.1))
    }
    let reply = expect_array(self.command(args))
    guard reply.length() == bucket.length() else {
      raise Protocol("unexpected MGET reply length")
    }
    for j, pair in bucket {
      out[pair.0] = expect_bytes(reply[j])
    }
  }
  out
}

///|
/// Execute a cross-slot `MSET` by grouping key/value pairs by hash slot.
pub async fn ClusterClient::mset_all(
  self : ClusterClient,
  pairs : Array[(String, String)],
) -> Unit raise RedisError {
  if pairs.length() == 0 {
    return
  }
  let groups : Map[Int32, Array[(String, String)]] = Map([])
  for pair in pairs {
    let slot = hash_slot(pair.0)
    match groups.get(slot) {
      Some(bucket) => bucket.push(pair)
      None => groups[slot] = [pair]
    }
  }
  for _, bucket in groups {
    let args : Array[Bytes] = [b"MSET"]
    for pair in bucket {
      args.push(arg_string(pair.0))
      args.push(arg_string(pair.1))
    }
    status_ok(self.command(args))
  }
}

///|
/// Execute a cross-slot `DEL` by grouping keys by hash slot and summing removed counts.
pub async fn ClusterClient::del_all(
  self : ClusterClient,
  keys : Array[String],
) -> Int64 raise RedisError {
  if keys.length() == 0 {
    return 0
  }
  let groups : Map[Int32, Array[String]] = Map([])
  for key in keys {
    let slot = hash_slot(key)
    match groups.get(slot) {
      Some(bucket) => bucket.push(key)
      None => groups[slot] = [key]
    }
  }
  let mut total : Int64 = 0
  for _, bucket in groups {
    let args : Array[Bytes] = [b"DEL"]
    for key in bucket {
      args.push(arg_string(key))
    }
    total += expect_int64(self.command(args))
  }
  total
}

///|
fn expect_kv_pairs(
  reply : @resp.RespValue,
) -> Array[(String, @resp.RespValue)] raise RedisError {
  match reply {
    @resp.RespMap(items) =>
      items.map(pair => (expect_string_value(pair.0), pair.1))
    @resp.Array(items) => {
      let out : Array[(String, @resp.RespValue)] = []
      for i = 0; i + 1 < items.length(); i = i + 2 {
        out.push((expect_string_value(items[i]), items[i + 1]))
      }
      out
    }
    other =>
      raise Protocol(
        "expected map or key-value array, got " + @resp.resp_kind(other),
      )
  }
}
