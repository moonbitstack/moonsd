// RESP — the Redis serialization protocol, value types, error classification,
// and streaming frame quotas. Pure bytes-in/bytes-out with zero socket I/O.

///|
/// A malformed, truncated, or quota-exceeding RESP frame.
pub(all) suberror RespError {
  RespError(String)
  Exceeded(String)
}

///|
/// Classify RESP codec failures for `@moonward`.
pub fn RespError::error_class(self : RespError) -> @moonward.ErrorClass {
  match self {
    Exceeded(_) => @moonward.Exceeded
    RespError(_) => @moonward.Refused
  }
}

///|
pub impl @moonward.ErrorClassified for RespError with fn error_class(self) {
  self.error_class()
}

///|
/// Limits enforced while decoding RESP frames to reject oversized or deeply nested input
/// before allocating large buffers.
#derive(Eq, Debug)
pub(all) struct FrameLimits {
  /// Maximum bytes allowed in a single bulk string, bulk error, or verbatim string.
  max_bulk : Int32
  /// Maximum elements allowed in a single array, set, push, or map container.
  max_elems : Int32
  /// Maximum nesting depth of recursive RESP containers.
  max_depth : Int32
}

///|
/// Default RESP frame limits (64 MiB bulk, 1M elements, 128 nesting levels).
pub let frame_default : FrameLimits = FrameLimits::{
  max_bulk: 67108864,
  max_elems: 1048576,
  max_depth: 128,
}

///|
/// Resolve `FrameLimits` with `@moonknob` precedence (`Preset < Config < Flat`).
#callsite(autofill(loc))
pub fn FrameLimits::resolve(
  config? : FrameLimits,
  max_bulk? : Int32,
  max_elems? : Int32,
  max_depth? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Extra,
  clash~ : @moonknob.OnClash[FrameLimits] = @moonknob.Ignore,
  loc~ : SourceLoc,
) -> FrameLimits {
  let merge = @moonknob.Merge::new(wins)
  let base = config.unwrap_or(frame_default)
  let resolved = FrameLimits::{
    max_bulk: merge.pick("max_bulk", base.max_bulk, max_bulk),
    max_elems: merge.pick("max_elems", base.max_elems, max_elems),
    max_depth: merge.pick("max_depth", base.max_depth, max_depth),
  }
  merge.settle(clash, base, resolved, "FrameLimits", loc~)
}

///|
/// A decoded RESP value. RESP2's null bulk string (`$-1`) and null array (`*-1`) both
/// decode to `Null`, unifying with RESP3's explicit null (`_`). `BulkString` carries
/// raw bytes (redis values are binary-safe); the text-line types carry the decoded
/// string.
#derive(Eq, Debug)
pub(all) enum RespValue {
  SimpleString(String)
  Error(String)
  Integer(Int64)
  BulkString(Bytes)
  Null
  Array(Array[RespValue])
  Boolean(Bool)
  Double(Double)
  BigNumber(String)
  BulkError(String)
  VerbatimString(String, Bytes)
  RespMap(Array[(RespValue, RespValue)])
  RespSet(Array[RespValue])
  Push(Array[RespValue])
}

///|
/// A short name for a value's RESP type, for error messages ("unexpected `<kind>`
/// reply") — `RespValue` derives `Eq`/`Debug` but not a renderable form.
pub fn resp_kind(value : RespValue) -> String {
  match value {
    SimpleString(_) => "simple-string"
    Error(_) => "error"
    Integer(_) => "integer"
    BulkString(_) => "bulk-string"
    Null => "null"
    Array(_) => "array"
    Boolean(_) => "boolean"
    Double(_) => "double"
    BigNumber(_) => "big-number"
    BulkError(_) => "bulk-error"
    VerbatimString(_, _) => "verbatim-string"
    RespMap(_) => "map"
    RespSet(_) => "set"
    Push(_) => "push"
  }
}

///|
pub extend RespValue with Debug::{to_repr}

///|
pub extend RespValue with Eq::{not_equal, equal}
