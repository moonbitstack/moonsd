// RedisTimeSeries range, multi-series, pivot, and metadata queries.

///|
/// `TS.RANGE key fromTimestamp toTimestamp [options]`: the samples in the range, oldest
/// first.
pub async fn Client::ts_range(
  self : Client,
  key : String,
  from_ : TimeBound,
  to : TimeBound,
  options? : RangeOptions,
) -> Array[Sample] raise RedisError {
  let args : Array[Bytes] = [
    b"TS.RANGE",
    arg_string(key),
    arg_string(from_.text()),
    arg_string(to.text()),
  ]
  push_range_options(args, options.unwrap_or(range_default))
  decode_samples(self.command(args))
}

///|
/// `TS.REVRANGE key fromTimestamp toTimestamp [options]`: the samples in the range, newest
/// first. The bounds keep the order `TS.RANGE` uses; only the reply is reversed.
pub async fn Client::ts_revrange(
  self : Client,
  key : String,
  from_ : TimeBound,
  to : TimeBound,
  options? : RangeOptions,
) -> Array[Sample] raise RedisError {
  let args : Array[Bytes] = [
    b"TS.REVRANGE",
    arg_string(key),
    arg_string(from_.text()),
    arg_string(to.text()),
  ]
  push_range_options(args, options.unwrap_or(range_default))
  decode_samples(self.command(args))
}

///|
/// `TS.MRANGE fromTimestamp toTimestamp [options] FILTER filter...`: the samples of every
/// series whose labels match, oldest first.
pub async fn Client::ts_mrange(
  self : Client,
  from_ : TimeBound,
  to : TimeBound,
  filters : Array[String],
  options? : MultiRangeOptions,
) -> Array[Series] raise RedisError {
  let args : Array[Bytes] = [
    b"TS.MRANGE",
    arg_string(from_.text()),
    arg_string(to.text()),
  ]
  let options = options.unwrap_or(multi_range_default)
  push_multi_range_options(args, options)
  args.push(b"FILTER")
  for filter in filters {
    args.push(arg_string(filter))
  }
  decode_series(self.command(args))
}

///|
/// `TS.MREVRANGE fromTimestamp toTimestamp [options] FILTER filter...`: the same, newest
/// first. The bounds keep the order `TS.MRANGE` uses.
pub async fn Client::ts_mrevrange(
  self : Client,
  from_ : TimeBound,
  to : TimeBound,
  filters : Array[String],
  options? : MultiRangeOptions,
) -> Array[Series] raise RedisError {
  let args : Array[Bytes] = [
    b"TS.MREVRANGE",
    arg_string(from_.text()),
    arg_string(to.text()),
  ]
  let options = options.unwrap_or(multi_range_default)
  push_multi_range_options(args, options)
  args.push(b"FILTER")
  for filter in filters {
    args.push(arg_string(filter))
  }
  decode_series(self.command(args))
}

///|
/// Append what a multi-series range query takes before its `FILTER`.
fn push_multi_range_options(
  args : Array[Bytes],
  options : MultiRangeOptions,
) -> Unit {
  push_label_options(args, options.with_labels, options.select_labels)
  push_range_options(args, options.range)
  match (options.group_by, options.reduce) {
    (Some(label), Some(reducer)) => {
      args.push(b"GROUPBY")
      args.push(arg_string(label))
      args.push(b"REDUCE")
      args.push(arg_string(reducer))
    }
    _ => ()
  }
  if options.exclude_empty {
    args.push(b"EXCLUDEEMPTY")
  }
}

///|
/// `TS.MGET [options] FILTER filter...`: the latest sample of every series whose labels
/// match.
pub async fn Client::ts_mget(
  self : Client,
  filters : Array[String],
  options? : MultiGetOptions,
) -> Array[Series] raise RedisError {
  let options = options.unwrap_or(multi_get_default)
  let args : Array[Bytes] = [b"TS.MGET"]
  push_label_options(args, options.with_labels, options.select_labels)
  if options.latest {
    args.push(b"LATEST")
  }
  args.push(b"FILTER")
  for filter in filters {
    args.push(arg_string(filter))
  }
  decode_series_points(self.command(args))
}

///|
/// A multi-series range reply as `Series` entries.
fn decode_series(reply : @resp.RespValue) -> Array[Series] raise RedisError {
  decode_series_impl(reply, false)
}

///|
/// A multi-series point reply, whose samples list holds at most one sample.
fn decode_series_points(
  reply : @resp.RespValue,
) -> Array[Series] raise RedisError {
  decode_series_impl(reply, true)
}

///|
/// A multi-series reply as `Series` entries. RESP2 writes `[key, labels, samples]` per
/// series; RESP3 keys a map by name and writes `[labels, aggregators, samples]`. `single`
/// says whether the last element is one sample rather than a list of them.
fn decode_series_impl(
  reply : @resp.RespValue,
  single : Bool,
) -> Array[Series] raise RedisError {
  let out : Array[Series] = []
  match reply {
    @resp.RespMap(pairs) =>
      for (name, value) in pairs {
        let parts = expect_array(value)
        guard parts.length() >= 2 else { raise Protocol("unexpected series") }
        out.push({
          key: expect_text(name),
          labels: decode_labels(parts[0]),
          samples: decode_last_samples(parts[parts.length() - 1], single),
        })
      }
    other =>
      for item in expect_array(other) {
        let parts = expect_array(item)
        guard parts.length() >= 3 else { raise Protocol("unexpected series") }
        out.push({
          key: expect_text(parts[0]),
          labels: decode_labels(parts[1]),
          samples: decode_last_samples(parts[2], single),
        })
      }
  }
  out
}

///|
/// The samples at the end of a series: a list of them, or the one a point query returns.
fn decode_last_samples(
  reply : @resp.RespValue,
  single : Bool,
) -> Array[Sample] raise RedisError {
  if !single {
    return decode_samples(reply)
  }
  let items = expect_array(reply)
  if items.length() == 0 {
    []
  } else {
    [decode_sample(reply)]
  }
}

///|
/// `TS.GET key [LATEST]`: the newest sample, or `None` when the series is empty.
pub async fn Client::ts_get(
  self : Client,
  key : String,
  latest? : Bool,
) -> Sample? raise RedisError {
  let args : Array[Bytes] = [b"TS.GET", arg_string(key)]
  if latest.unwrap_or(false) {
    args.push(b"LATEST")
  }
  match self.command(args) {
    @resp.Null => None
    other => Some(decode_sample(other))
  }
}
