// RedisTimeSeries creation, mutation, and compaction rule commands.

///|
/// `TS.CREATE key [RETENTION ms] [ENCODING COMPRESSED|UNCOMPRESSED] [CHUNK_SIZE bytes]
/// [DUPLICATE_POLICY policy] [IGNORE max_time_diff max_val_diff] [LABELS ...]`: create a
/// series, optionally dropping samples older than `retention`.
pub async fn Client::ts_create(
  self : Client,
  key : String,
  retention? : Int64,
  uncompressed? : Bool,
  chunk_size? : Int64,
  duplicate_policy? : String,
  ignore_max_time_diff? : Int64,
  ignore_max_val_diff? : Double,
  labels? : Array[(String, String)],
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"TS.CREATE", arg_string(key)]
  push_some(args, b"RETENTION", retention.map(arg_int64))
  if uncompressed.unwrap_or(false) {
    args.push(b"ENCODING")
    args.push(b"UNCOMPRESSED")
  }
  push_some(args, b"CHUNK_SIZE", chunk_size.map(arg_int64))
  push_some(args, b"DUPLICATE_POLICY", duplicate_policy.map(arg_string))
  match (ignore_max_time_diff, ignore_max_val_diff) {
    (Some(time), Some(value)) => {
      args.push(b"IGNORE")
      args.push(arg_int64(time))
      args.push(arg_double(value))
    }
    _ => ()
  }
  push_ts_labels(args, labels)
  status_ok(self.command(args))
}

///|
/// `TS.ALTER key [RETENTION ms] [CHUNK_SIZE bytes] [DUPLICATE_POLICY policy]
/// [IGNORE ...] [LABELS ...]`: change a series' settings; `LABELS` replaces the label set.
pub async fn Client::ts_alter(
  self : Client,
  key : String,
  retention? : Int64,
  chunk_size? : Int64,
  duplicate_policy? : String,
  ignore_max_time_diff? : Int64,
  ignore_max_val_diff? : Double,
  labels? : Array[(String, String)],
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"TS.ALTER", arg_string(key)]
  push_some(args, b"RETENTION", retention.map(arg_int64))
  push_some(args, b"CHUNK_SIZE", chunk_size.map(arg_int64))
  push_some(args, b"DUPLICATE_POLICY", duplicate_policy.map(arg_string))
  match (ignore_max_time_diff, ignore_max_val_diff) {
    (Some(time), Some(value)) => {
      args.push(b"IGNORE")
      args.push(arg_int64(time))
      args.push(arg_double(value))
    }
    _ => ()
  }
  push_ts_labels(args, labels)
  status_ok(self.command(args))
}

///|
/// `TS.ADD key timestamp value [RETENTION ms] [ENCODING ...] [CHUNK_SIZE bytes]
/// [ON_DUPLICATE policy] [LABELS ...]`: append one sample, returning its timestamp.
pub async fn Client::ts_add(
  self : Client,
  key : String,
  timestamp : Int64,
  value : Double,
  retention? : Int64,
  uncompressed? : Bool,
  chunk_size? : Int64,
  on_duplicate? : String,
  labels? : Array[(String, String)],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [
    b"TS.ADD",
    arg_string(key),
    arg_int64(timestamp),
    arg_double(value),
  ]
  push_some(args, b"RETENTION", retention.map(arg_int64))
  if uncompressed.unwrap_or(false) {
    args.push(b"ENCODING")
    args.push(b"UNCOMPRESSED")
  }
  push_some(args, b"CHUNK_SIZE", chunk_size.map(arg_int64))
  push_some(args, b"ON_DUPLICATE", on_duplicate.map(arg_string))
  push_ts_labels(args, labels)
  expect_int64(self.command(args))
}

///|
/// `TS.MADD key timestamp value [key timestamp value ...]`: append several samples at once,
/// returning each timestamp, `None` where that sample was refused.
pub async fn Client::ts_madd(
  self : Client,
  samples : Array[(String, Int64, Double)],
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"TS.MADD"]
  for (key, timestamp, value) in samples {
    args.push(arg_string(key))
    args.push(arg_int64(timestamp))
    args.push(arg_double(value))
  }
  let out : Array[Int64?] = []
  for item in expect_array(self.command(args)) {
    match item {
      @resp.Error(_) | @resp.BulkError(_) => out.push(None)
      other => out.push(Some(expect_int64(other)))
    }
  }
  out
}

///|
/// `TS.INCRBY key value [TIMESTAMP ts] [RETENTION ms] [ENCODING ...] [CHUNK_SIZE bytes]
/// [DUPLICATE_POLICY policy] [LABELS ...]`: add `value` to the sample at `timestamp`,
/// creating the sample when there is none, and return the timestamp.
pub async fn Client::ts_incrby(
  self : Client,
  key : String,
  value : Double,
  timestamp? : Int64,
  retention? : Int64,
  uncompressed? : Bool,
  chunk_size? : Int64,
  duplicate_policy? : String,
  labels? : Array[(String, String)],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"TS.INCRBY", arg_string(key), arg_double(value)]
  push_some(args, b"TIMESTAMP", timestamp.map(arg_int64))
  push_some(args, b"RETENTION", retention.map(arg_int64))
  if uncompressed.unwrap_or(false) {
    args.push(b"ENCODING")
    args.push(b"UNCOMPRESSED")
  }
  push_some(args, b"CHUNK_SIZE", chunk_size.map(arg_int64))
  push_some(args, b"DUPLICATE_POLICY", duplicate_policy.map(arg_string))
  push_ts_labels(args, labels)
  expect_int64(self.command(args))
}

///|
/// `TS.DECRBY key value [TIMESTAMP ts] ...`: subtract `value` from the sample at
/// `timestamp`, returning the timestamp.
pub async fn Client::ts_decrby(
  self : Client,
  key : String,
  value : Double,
  timestamp? : Int64,
  retention? : Int64,
  uncompressed? : Bool,
  chunk_size? : Int64,
  duplicate_policy? : String,
  labels? : Array[(String, String)],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"TS.DECRBY", arg_string(key), arg_double(value)]
  push_some(args, b"TIMESTAMP", timestamp.map(arg_int64))
  push_some(args, b"RETENTION", retention.map(arg_int64))
  if uncompressed.unwrap_or(false) {
    args.push(b"ENCODING")
    args.push(b"UNCOMPRESSED")
  }
  push_some(args, b"CHUNK_SIZE", chunk_size.map(arg_int64))
  push_some(args, b"DUPLICATE_POLICY", duplicate_policy.map(arg_string))
  push_ts_labels(args, labels)
  expect_int64(self.command(args))
}

///|
/// `TS.DEL key fromTimestamp toTimestamp`: delete the samples in the range, returning how
/// many were removed.
pub async fn Client::ts_del(
  self : Client,
  key : String,
  from_ : String,
  to : String,
) -> Int64 raise RedisError {
  expect_int64(
    self.command([b"TS.DEL", arg_string(key), arg_string(from_), arg_string(to)]),
  )
}

///|
/// `TS.CREATERULE source destination AGGREGATION aggregator bucketDuration
/// [alignTimestamp]`: compact `source` into `destination` in buckets of `bucket` ms.
pub async fn Client::ts_createrule(
  self : Client,
  source : String,
  destination : String,
  aggregator : String,
  bucket : Int64,
  align_timestamp? : Int64,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [
    b"TS.CREATERULE",
    arg_string(source),
    arg_string(destination),
    b"AGGREGATION",
    arg_string(aggregator),
    arg_int64(bucket),
  ]
  push_some(args, b"", align_timestamp.map(arg_int64))
  status_ok(self.command(args))
}

///|
/// `TS.DELETERULE source destination`: stop compacting `source` into `destination`.
pub async fn Client::ts_deleterule(
  self : Client,
  source : String,
  destination : String,
) -> Unit raise RedisError {
  status_ok(
    self.command([b"TS.DELETERULE", arg_string(source), arg_string(destination)]),
  )
}
