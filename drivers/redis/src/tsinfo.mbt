// RedisTimeSeries metadata, label lookup, read, and pivot queries.

///|
/// `TS.INFO key`: the series' size, settings, labels and compaction rules.
pub async fn Client::ts_info(
  self : Client,
  key : String,
) -> TsInfo raise RedisError {
  let reply = self.command([b"TS.INFO", arg_string(key)])
  let info = decode_info(reply)
  let mut labels : Array[(String, String)] = []
  let mut rules : Array[CompactionRule] = []
  // Labels and rules are nested lists, which the flat `Info` view drops, so they are read
  // from the reply itself.
  for (name, value) in field_pairs(reply) {
    match name {
      "labels" => labels = decode_labels(value)
      "rules" => rules = decode_rules(value)
      _ => ()
    }
  }
  {
    total_samples: info.int("totalSamples").unwrap_or(0),
    memory_usage: info.int("memoryUsage").unwrap_or(0),
    first_timestamp: info.int("firstTimestamp").unwrap_or(0),
    last_timestamp: info.int("lastTimestamp").unwrap_or(0),
    retention_millis: info.int("retentionTime").unwrap_or(0),
    chunk_count: info.int("chunkCount").unwrap_or(0),
    chunk_size: info.int("chunkSize").unwrap_or(0),
    chunk_type: info.text("chunkType").unwrap_or(""),
    duplicate_policy: info.text("duplicatePolicy").unwrap_or(""),
    labels,
    source_key: info.text("sourceKey"),
    rules,
    ignore_max_time_diff: info.int("ignoreMaxTimeDiff").unwrap_or(0),
    ignore_max_val_diff: info.double("ignoreMaxValDiff").unwrap_or(0.0),
  }
}

///|
/// The compaction rules of a series: a list of `[destination, bucket, aggregator, align]`
/// under RESP2, a map keyed by destination under RESP3.
fn decode_rules(
  reply : @resp.RespValue,
) -> Array[CompactionRule] raise RedisError {
  let rules : Array[CompactionRule] = []
  match reply {
    @resp.RespMap(pairs) =>
      for (destination, body) in pairs {
        let parts = expect_array(body)
        guard parts.length() >= 2 else {
          raise Protocol("unexpected compaction rule body")
        }
        rules.push({
          destination: expect_text(destination),
          bucket: expect_int64(parts[0]),
          aggregator: expect_text(parts[1]),
        })
      }
    @resp.Array(items) =>
      for item in items {
        let parts = expect_array(item)
        guard parts.length() >= 3 else {
          raise Protocol("unexpected compaction rule")
        }
        rules.push({
          destination: expect_text(parts[0]),
          bucket: expect_int64(parts[1]),
          aggregator: expect_text(parts[2]),
        })
      }
    @resp.Null => ()
    other =>
      raise Protocol("expected compaction rules, got " + @resp.resp_kind(other))
  }
  rules
}

///|
/// `TS.QUERYINDEX filter...`: the keys whose labels match every filter.
pub async fn Client::ts_queryindex(
  self : Client,
  filters : Array[String],
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [b"TS.QUERYINDEX"]
  for filter in filters {
    args.push(arg_string(filter))
  }
  expect_text_list(self.command(args))
}

///|
/// `TS.QUERYLABELS [FILTER filter...]`: every label name in use.
pub async fn Client::ts_querylabels(
  self : Client,
  filters? : Array[String],
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [b"TS.QUERYLABELS", b"LABELS"]
  match filters {
    Some(filters) =>
      if filters.length() > 0 {
        args.push(b"FILTER")
        for filter in filters {
          args.push(arg_string(filter))
        }
      }
    None => ()
  }
  expect_text_list(self.command(args))
}

///|
/// `TS.QUERYLABELS VALUES label [FILTER filter...]`: every value of one label in use.
pub async fn Client::ts_querylabel_values(
  self : Client,
  label : String,
  filters? : Array[String],
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [b"TS.QUERYLABELS", b"VALUES", arg_string(label)]
  match filters {
    Some(filters) =>
      if filters.length() > 0 {
        args.push(b"FILTER")
        for filter in filters {
          args.push(arg_string(filter))
        }
      }
    None => ()
  }
  expect_text_list(self.command(args))
}

///|
/// `TS.READ key timestamp [BLOCK ms count] [MAX_COUNT n]`: up to `max_count` samples from
/// `timestamp` on, waiting for at least `block`'s count when it is given.
pub async fn Client::ts_read(
  self : Client,
  key : String,
  timestamp : Int64,
  block? : (Int64, Int64),
  max_count? : Int64,
) -> Array[Sample] raise RedisError {
  let args : Array[Bytes] = [b"TS.READ", arg_string(key), arg_int64(timestamp)]
  match block {
    Some((milliseconds, min_count)) => {
      args.push(b"BLOCK")
      args.push(arg_int64(milliseconds))
      args.push(arg_int64(min_count))
    }
    None => ()
  }
  push_some(args, b"MAX_COUNT", max_count.map(arg_int64))
  decode_samples(self.command(args))
}

///|
/// `TS.NRANGE numkeys key... fromTimestamp toTimestamp [options]`: the samples of several
/// series pivoted by timestamp, one value column per key in the order the keys are given.
pub async fn Client::ts_nrange(
  self : Client,
  keys : Array[String],
  from_ : TimeBound,
  to : TimeBound,
  options? : RangeOptions,
) -> Array[PivotRow] raise RedisError {
  let args : Array[Bytes] = [b"TS.NRANGE", arg_int(keys.length())]
  for key in keys {
    args.push(arg_string(key))
  }
  args.push(arg_string(from_.text()))
  args.push(arg_string(to.text()))
  push_range_options(args, options.unwrap_or(range_default))
  decode_pivot(self.command(args))
}

///|
/// `TS.NREVRANGE numkeys key... fromTimestamp toTimestamp [options]`: the same, newest
/// first. The bounds keep the order `TS.NRANGE` uses.
pub async fn Client::ts_nrevrange(
  self : Client,
  keys : Array[String],
  from_ : TimeBound,
  to : TimeBound,
  options? : RangeOptions,
) -> Array[PivotRow] raise RedisError {
  let args : Array[Bytes] = [b"TS.NREVRANGE", arg_int(keys.length())]
  for key in keys {
    args.push(arg_string(key))
  }
  args.push(arg_string(from_.text()))
  args.push(arg_string(to.text()))
  push_range_options(args, options.unwrap_or(range_default))
  decode_pivot(self.command(args))
}

///|
/// A pivoted reply: `[timestamp, [value per key]]`, with `NaN` where a key has no sample.
fn decode_pivot(reply : @resp.RespValue) -> Array[PivotRow] raise RedisError {
  let out : Array[PivotRow] = []
  for item in expect_array(reply) {
    let parts = expect_array(item)
    guard parts.length() >= 2 else { raise Protocol("unexpected pivoted row") }
    let values : Array[Double?] = []
    for value in expect_array(parts[1]) {
      let sample = numeric_value(value)
      values.push(if sample.is_nan() { None } else { Some(sample) })
    }
    out.push({ timestamp: expect_int64(parts[0]), values, })
  }
  out
}
