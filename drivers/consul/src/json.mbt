// Package-private JSON and URL encoding helpers built on `@moonjson` and
// `@moonurl` so internal glue never leaks into the public `.mbti`.

///|
/// The JSON `null`, built through `Unit`'s `ToJson`.
fn json_null() -> Json {
  @json.to_json(())
}

///|
/// The object map behind a `Json`, or an empty map when it is not an object.
fn json_map(j : Json) -> Map[String, Json] {
  @moonjson.as_object(j).unwrap_or(Map([]))
}

///|
/// The array behind a `Json`, or an empty array when it is not an array.
fn json_array(j : Json) -> Array[Json] {
  @moonjson.as_array(j).unwrap_or([])
}

///|
/// A `Json` as a bool: `true` only for `True`.
fn json_bool(j : Json) -> Bool {
  @moonjson.as_bool(j).unwrap_or(false)
}

///|
/// The `key` value as a string, or `""` when absent or not a string.
fn jstr(m : Map[String, Json], key : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
/// The `key` value as a string, or `None`.
fn jstr_opt(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
/// The `key` value as an `Int32`, or `0` when absent or not a number.
fn ji32(m : Map[String, Json], key : String) -> Int32 {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
/// The `key` value as an `Int32`, or `None`.
fn ji32_opt(m : Map[String, Json], key : String) -> Int32? {
  match m.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
/// The `key` value as an `Int64`, or `None`.
fn ji64_opt(m : Map[String, Json], key : String) -> Int64? {
  match m.get(key) {
    Some(Number(n, ..)) => Some(n.to_int64())
    _ => None
  }
}

///|
/// The `key` value as a `UInt64`, or `0`.
fn ju64(m : Map[String, Json], key : String) -> UInt64 {
  ju64_opt(m, key).unwrap_or(0UL)
}

///|
/// The `key` value as a `UInt64`, or `None`.
fn ju64_opt(m : Map[String, Json], key : String) -> UInt64? {
  match m.get(key) {
    Some(Number(_, repr=Some(text))) => Some(parse_u64(text))
    Some(Number(n, ..)) => Some(n.to_uint64())
    _ => None
  }
}

///|
/// The `key` value as a `Double`, or `None`.
fn jdouble_opt(m : Map[String, Json], key : String) -> Double? {
  match m.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
/// The `key` value as a nested object, or `None`.
fn jobj_opt(m : Map[String, Json], key : String) -> Map[String, Json]? {
  match m.get(key) {
    Some(Object(o)) => Some(o)
    _ => None
  }
}

///|
/// The `key` value as a bool, `false` when absent or not a bool.
fn jbool(m : Map[String, Json], key : String) -> Bool {
  jbool_opt(m, key).unwrap_or(false)
}

///|
/// The `key` value as a bool, or `None`.
fn jbool_opt(m : Map[String, Json], key : String) -> Bool? {
  match m.get(key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
/// The `key` value as an array, or `[]` when absent or not an array.
fn jarray(m : Map[String, Json], key : String) -> Array[Json] {
  match m.get(key) {
    Some(Array(a)) => a
    _ => []
  }
}

///|
/// The `key` value as a string array, or `None`.
fn jstr_array_opt(m : Map[String, Json], key : String) -> Array[String]? {
  match m.get(key) {
    Some(Array(a)) => {
      let out : Array[String] = []
      for item in a {
        if item is String(s) {
          out.push(s)
        }
      }
      Some(out)
    }
    _ => None
  }
}

///|
/// The `key` value as a `String` map, or `None`.
fn jmap_opt(m : Map[String, Json], key : String) -> Map[String, String]? {
  match m.get(key) {
    Some(Object(o)) => {
      let out : Map[String, String] = Map([])
      for k, v in o {
        if v is String(s) {
          out[k] = s
        }
      }
      Some(out)
    }
    _ => None
  }
}

///|
/// The `key` value as bytes, base64-decoded, or `None`.
fn jbytes_b64_opt(m : Map[String, Json], key : String) -> Bytes? {
  match m.get(key) {
    Some(String(s)) =>
      if s == "" {
        Some(b"")
      } else {
        Some(@base64.decode_lossy(s))
      }
    _ => None
  }
}

///|
/// An empty JSON object to fill with `put_*`.
fn jobj() -> Map[String, Json] {
  Map([])
}

///|
/// A `String` map as a JSON object.
fn map_to_json(m : Map[String, String]) -> Json {
  let out : Map[String, Json] = Map([])
  for k, v in m {
    out[k] = @json.to_json(v)
  }
  @json.to_json(out)
}

///|
/// Set `m[key]` when `v` is `Some`, leaving it out when `None`.
fn put_str(m : Map[String, Json], key : String, v : String?) -> Unit {
  match v {
    Some(s) => m[key] = @json.to_json(s)
    None => ()
  }
}

///|
/// Set an `Int32` field when `Some`.
fn put_i32(m : Map[String, Json], key : String, v : Int32?) -> Unit {
  match v {
    Some(n) => m[key] = @json.to_json(n)
    None => ()
  }
}

///|
/// Set an `Int64` field when `Some`.
fn put_i64(m : Map[String, Json], key : String, v : Int64?) -> Unit {
  match v {
    Some(n) => m[key] = Json::number(n.to_double(), repr=n.to_string())
    None => ()
  }
}

///|
/// Set a `UInt64` field when `Some`, with its text so that a large one survives.
fn put_u64(m : Map[String, Json], key : String, v : UInt64?) -> Unit {
  match v {
    Some(n) => m[key] = Json::number(n.to_double(), repr=n.to_string())
    None => ()
  }
}

///|
/// Set a bool field when `Some`.
fn put_bool(m : Map[String, Json], key : String, v : Bool?) -> Unit {
  match v {
    Some(b) => m[key] = @json.to_json(b)
    None => ()
  }
}

///|
/// Set a nested JSON value when `Some`.
fn put_json(m : Map[String, Json], key : String, v : Json?) -> Unit {
  match v {
    Some(j) => m[key] = j
    None => ()
  }
}

///|
/// Set a string-array field when `Some`.
fn put_str_array(
  m : Map[String, Json],
  key : String,
  v : Array[String]?,
) -> Unit {
  match v {
    Some(items) => {
      let arr : Array[Json] = []
      for item in items {
        arr.push(@json.to_json(item))
      }
      m[key] = @json.to_json(arr)
    }
    None => ()
  }
}

///|
/// Parse a decimal `UInt64` from a string, returning `0UL` on non-numeric input.
fn parse_u64(s : StringView) -> UInt64 {
  let mut n = 0UL
  for ch in s {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      break
    }
    n = n * 10UL + (code - 48).to_uint64()
  }
  n
}

///|
/// The leading decimal integer of `s`, or `0`.
fn parse_i64(s : StringView) -> Int64 {
  let text = s.to_owned()
  let mut n : Int64 = 0L
  let mut neg = false
  let mut started = false
  for ch in text {
    let code = ch.to_int()
    if !started && code == 45 {
      neg = true
      started = true
      continue
    }
    if code < 48 || code > 57 {
      break
    }
    started = true
    n = n * 10L + (code - 48).to_int64()
  }
  if neg {
    -n
  } else {
    n
  }
}

///|
/// Percent-encode a path segment or query component via `@moonurl`.
fn url_encode(s : String) -> String {
  @moonurl.escape_text(s[:], kind=@moonurl.Kind::Bare)
}

///|
/// Percent-encode a slash-separated key path while keeping `/` separators.
fn url_encode_path(s : String) -> String {
  let parts : Array[String] = []
  for part in s.split("/") {
    parts.push(url_encode(part.to_owned()))
  }
  parts.join("/")
}
