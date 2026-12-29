// The time series commands. A key holds a stream of (timestamp, value) samples with
// retention, labels for filtering, and optional compaction rules that roll samples into
// another series. A sample crosses the wire as text under RESP2 and as a double under
// RESP3; both arrive as a `Sample` here.
// https://redis.io/docs/latest/commands/?group=timeseries

///|
/// One sample: when it was recorded, and what it measured.
#derive(Eq, Debug)
pub(all) struct Sample {
  timestamp : Int64
  value : Double
}

///|
pub extend Sample with Debug::{to_repr}

///|
pub extend Sample with Eq::{not_equal, equal}

///|
/// One series of a multi-series reply: its key, its labels, and the samples the query
/// selected.
pub(all) struct Series {
  key : String
  labels : Array[(String, String)]
  samples : Array[Sample]
}

///|
/// One row of a reply pivoted by timestamp: the timestamp and one value per key, `None`
/// where that key has no sample there.
pub(all) struct PivotRow {
  timestamp : Int64
  values : Array[Double?]
}

///|
/// A point in a range query: the earliest sample the series has, the latest, or a
/// timestamp.
#derive(Eq, Debug)
pub(all) enum TimeBound {
  Min
  Max
  At(Int64)
}

///|
pub extend TimeBound with Debug::{to_repr}

///|
pub extend TimeBound with Eq::{not_equal, equal}

///|
/// The `-`, `+` or decimal text a range query writes for this bound.
pub fn TimeBound::text(self : TimeBound) -> String {
  match self {
    Min => "-"
    Max => "+"
    At(t) => t.to_string()
  }
}

///|
/// The options a range query takes: paging, filtering, and how to bucket the samples.
pub(all) struct RangeOptions {
  /// Report the compacted value of a partial bucket at the end.
  latest : Bool
  /// Keep only these timestamps.
  filter_by_ts : Array[Int64]
  /// Keep only samples in this value range.
  filter_by_value : (Double, Double)?
  /// The most samples to return; 0 returns them all.
  count : Int64
  /// `avg`, `sum`, `min`, `max`, `range`, `count`, `first`, `last`, `std.p`, `std.s`,
  /// `var.p`, `var.s` or `twa`.
  aggregation : String?
  /// The width of each aggregation bucket, in milliseconds.
  bucket : Int64
  /// Where buckets start: a timestamp, `-` (the range start) or `+` (the range end).
  align : String?
  /// How a bucket is stamped: `-`, `+` or `~`.
  bucket_timestamp : String?
  /// Report buckets with no samples as well.
  empty : Bool
}

///|
/// Range options at their documented defaults.
pub let range_default : RangeOptions = RangeOptions::{
  latest: false,
  filter_by_ts: [],
  filter_by_value: None,
  count: 0,
  aggregation: None,
  bucket: 0,
  align: None,
  bucket_timestamp: None,
  empty: false,
}

///|
/// The options a multi-series query adds: which labels to carry, and how to group.
pub(all) struct MultiRangeOptions {
  range : RangeOptions
  /// Carry each series' labels into the reply.
  with_labels : Bool
  /// Carry only these labels.
  select_labels : Array[String]
  /// Group the series by this label instead of returning each on its own.
  group_by : String?
  /// The reducer the grouped series share.
  reduce : String?
  /// Leave out a series whose sample list came back empty.
  exclude_empty : Bool
}

///|
/// Multi-series range options at their documented defaults.
pub let multi_range_default : MultiRangeOptions = MultiRangeOptions::{
  range: range_default,
  with_labels: false,
  select_labels: [],
  group_by: None,
  reduce: None,
  exclude_empty: false,
}

///|
/// The options a multi-series point query takes.
pub(all) struct MultiGetOptions {
  with_labels : Bool
  select_labels : Array[String]
  latest : Bool
}

///|
/// Multi-series get options at their documented defaults.
pub let multi_get_default : MultiGetOptions = MultiGetOptions::{
  with_labels: false,
  select_labels: [],
  latest: false,
}

///|
/// A compaction rule: the series this one rolls into, how wide each bucket is, and how the
/// bucket is reduced.
pub(all) struct CompactionRule {
  destination : String
  bucket : Int64
  aggregator : String
}

///|
/// What `TS.INFO` reports about a series.
pub(all) struct TsInfo {
  total_samples : Int64
  memory_usage : Int64
  first_timestamp : Int64
  last_timestamp : Int64
  retention_millis : Int64
  chunk_count : Int64
  chunk_size : Int64
  /// `compressed` or `uncompressed`.
  chunk_type : String
  duplicate_policy : String
  labels : Array[(String, String)]
  /// The series this one compacts from, when it is a compaction target.
  source_key : String?
  rules : Array[CompactionRule]
  ignore_max_time_diff : Int64
  ignore_max_val_diff : Double
}

///|
/// One `[timestamp, value]` pair.
fn decode_sample(reply : @resp.RespValue) -> Sample raise RedisError {
  let pair = expect_array(reply)
  guard pair.length() >= 2 else { raise Protocol("unexpected sample") }
  { timestamp: expect_int64(pair[0]), value: numeric_value(pair[1]), }
}

///|
/// A list of `[timestamp, value]` pairs.
fn decode_samples(reply : @resp.RespValue) -> Array[Sample] raise RedisError {
  expect_array(reply).map(decode_sample)
}

///|
/// The `[name, value]` pairs of a label set, from the map RESP3 sends or the array RESP2
/// sends.
fn decode_labels(
  reply : @resp.RespValue,
) -> Array[(String, String)] raise RedisError {
  let out : Array[(String, String)] = []
  match reply {
    @resp.RespMap(pairs) =>
      for (name, value) in pairs {
        out.push((expect_text(name), expect_text(value)))
      }
    other =>
      for item in expect_array(other) {
        let pair = expect_array(item)
        guard pair.length() >= 2 else { raise Protocol("unexpected label") }
        out.push((expect_text(pair[0]), expect_text(pair[1])))
      }
  }
  out
}

///|
/// Append the range options both the single and multi-series queries share.
fn push_range_options(args : Array[Bytes], options : RangeOptions) -> Unit {
  if options.latest {
    args.push(b"LATEST")
  }
  if options.filter_by_ts.length() > 0 {
    args.push(b"FILTER_BY_TS")
    for ts in options.filter_by_ts {
      args.push(arg_int64(ts))
    }
  }
  match options.filter_by_value {
    Some((min, max)) => {
      args.push(b"FILTER_BY_VALUE")
      args.push(arg_double(min))
      args.push(arg_double(max))
    }
    None => ()
  }
  if options.count > 0 {
    args.push(b"COUNT")
    args.push(arg_int64(options.count))
  }
  match options.aggregation {
    Some(aggregator) => {
      match options.align {
        Some(align) => {
          args.push(b"ALIGN")
          args.push(arg_string(align))
        }
        None => ()
      }
      args.push(b"AGGREGATION")
      args.push(arg_string(aggregator))
      args.push(arg_int64(options.bucket))
      match options.bucket_timestamp {
        Some(stamp) => {
          args.push(b"BUCKETTIMESTAMP")
          args.push(arg_string(stamp))
        }
        None => ()
      }
      if options.empty {
        args.push(b"EMPTY")
      }
    }
    None => ()
  }
}

///|
/// Append the label options a multi-series query takes.
fn push_label_options(
  args : Array[Bytes],
  with_labels : Bool,
  select_labels : Array[String],
) -> Unit {
  if select_labels.length() > 0 {
    args.push(b"SELECTED_LABELS")
    for label in select_labels {
      args.push(arg_string(label))
    }
  } else if with_labels {
    args.push(b"WITHLABELS")
  }
}

///|
/// Append the `LABELS` block `TS.CREATE` and its kin take.
fn push_ts_labels(
  args : Array[Bytes],
  labels : Array[(String, String)]?,
) -> Unit {
  match labels {
    Some(pairs) =>
      if pairs.length() > 0 {
        args.push(b"LABELS")
        for (name, value) in pairs {
          args.push(arg_string(name))
          args.push(arg_string(value))
        }
      }
    None => ()
  }
}
