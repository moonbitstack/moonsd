// Maintenance: cluster status, alarms, defragment, hash_kv, leader moves,
// and snapshot streaming (`etcdserverpb.Maintenance`).

///|
/// A typed handle for the Maintenance service. Obtain it with `client.maintenance()`.
pub struct Maintenance {
  client : Client
}

///|
/// The status of the member this handle reaches: version, db size, leader, raft
/// indices, and any active alarms.
pub async fn Maintenance::status(
  self : Maintenance,
) -> StatusResponse raise EtcdError {
  self.client.rpc(
    "/etcdserverpb.Maintenance/Status",
    b"",
    @moonetcd.StatusResponse::decode,
  )
}

///|
/// Compute the MVCC key-value hash at `revision` (or latest when `revision` is 0).
pub async fn Maintenance::hash_kv(
  self : Maintenance,
  revision~ : Int64 = 0L,
) -> HashKVResponse raise EtcdError {
  let w = @proto.Writer::new()
  if revision != 0L {
    w.int64(1, revision)
  }
  self.client.rpc(
    "/etcdserverpb.Maintenance/HashKV",
    w.to_bytes(),
    @moonetcd.HashKVResponse::decode,
  )
}

///|
/// Get, activate, or deactivate an alarm. `alarm` selects the alarm type; use `Get`
/// with `None` to read them all.
pub async fn Maintenance::alarm(
  self : Maintenance,
  action : AlarmAction,
  member_id : UInt64,
  alarm : AlarmType,
) -> AlarmResponse raise EtcdError {
  let req = @moonetcd.AlarmRequest::{ action, member_id, alarm, }
  self.client.rpc(
    "/etcdserverpb.Maintenance/Alarm",
    req.encode(),
    @moonetcd.AlarmResponse::decode,
  )
}

///|
/// Defragment the member's backend database.
pub async fn Maintenance::defragment(
  self : Maintenance,
) -> DefragmentResponse raise EtcdError {
  self.client.rpc(
    "/etcdserverpb.Maintenance/Defragment",
    b"",
    @moonetcd.DefragmentResponse::decode,
  )
}

///|
/// Transfer leadership of the cluster to member `target_id`.
pub async fn Maintenance::move_leader(
  self : Maintenance,
  target_id : UInt64,
) -> MoveLeaderResponse raise EtcdError {
  let req = @moonetcd.MoveLeaderRequest::{ target_id, }
  self.client.rpc(
    "/etcdserverpb.Maintenance/MoveLeader",
    req.encode(),
    @moonetcd.MoveLeaderResponse::decode,
  )
}

///|
/// Stream a point-in-time snapshot of the backend, passing each `(chunk, remaining_bytes)`
/// to `sink` and returning total bytes written.
pub async fn Maintenance::snapshot_to(
  self : Maintenance,
  sink : async (BytesView, Int64) -> Unit,
) -> Int64 {
  let blobs = self.client.rpc_stream("/etcdserverpb.Maintenance/Snapshot", b"")
  let mut total = 0L
  for b in blobs {
    let resp = @moonetcd.SnapshotResponse::decode(b) catch {
      _ => raise refused(13, "decode SnapshotResponse failed")
    }
    sink(resp.blob[:], resp.remaining_bytes)
    total = total + resp.blob.length().to_int64()
  }
  total
}

///|
/// Stream a point-in-time snapshot of the backend, returned as its ordered blobs.
pub async fn Maintenance::snapshot(
  self : Maintenance,
) -> Array[SnapshotResponse] raise EtcdError {
  let blobs = self.client.rpc_stream("/etcdserverpb.Maintenance/Snapshot", b"")
  let out : Array[SnapshotResponse] = []
  for b in blobs {
    out.push(@moonetcd.SnapshotResponse::decode(b)) catch {
      _ => raise refused(13, "decode SnapshotResponse failed")
    }
  }
  out
}
