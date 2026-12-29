// RESP wire decoder with zero-copy `BytesView` entrypoints and `FrameLimits` checks.

///|
/// Decode exactly one RESP value from `data`, requiring it to consume the whole input.
/// Trailing bytes after a complete value are a framing error.
pub fn RespValue::decode(data : Bytes) -> RespValue raise RespError {
  RespValue::decode_view(data[:])
}

///|
/// Decode exactly one RESP value from a `BytesView`, enforcing `limits`.
pub fn RespValue::decode_view(
  data : BytesView,
  limits~ : FrameLimits = frame_default,
) -> RespValue raise RespError {
  let reader = RespReader::from_view(data, limits~)
  let value = reader.read()
  if !reader.at_end() {
    raise RespError("trailing bytes after RESP value")
  }
  value
}

///|
/// Decode the first RESP value from `self`, leaving any trailing bytes for the caller.
pub fn RespReader::decode_first(self : RespReader) -> RespValue raise RespError {
  self.read()
}

///|
/// A cursor over a RESP byte stream, decoding one value at a time. A socket client
/// feeds it a buffered reply; `read` advances past exactly one value, so several
/// pipelined replies decode in sequence.
pub struct RespReader {
  data : BytesView
  mut pos : Int32
  limits : FrameLimits
}

///|
/// A reader positioned at the start of `data`.
pub fn RespReader::new(
  data : Bytes,
  limits~ : FrameLimits = frame_default,
) -> RespReader {
  { data: data[:], pos: 0, limits, }
}

///|
/// A zero-copy reader positioned at the start of `data`.
pub fn RespReader::from_view(
  data : BytesView,
  limits~ : FrameLimits = frame_default,
) -> RespReader {
  { data, pos: 0, limits, }
}

///|
/// Whether every byte has been consumed.
pub fn RespReader::at_end(self : RespReader) -> Bool {
  self.pos >= self.data.length()
}

///|
/// The bytes from the cursor to the end, as a fresh slice (the remainder of a stream).
pub fn RespReader::rest(self : RespReader) -> Bytes {
  self.data[self.pos:].to_owned()
}

///|
/// Decode the next RESP value, advancing the cursor past it.
pub fn RespReader::read(self : RespReader) -> RespValue raise RespError {
  self.read_depth(0)
}

///|
fn RespReader::read_depth(
  self : RespReader,
  depth : Int32,
) -> RespValue raise RespError {
  if depth > self.limits.max_depth {
    raise Exceeded(
      "RESP nesting depth exceeds limit " + self.limits.max_depth.to_string(),
    )
  }
  let marker = self.next_byte()
  match marker {
    b'+' => SimpleString(self.read_line_text())
    b'-' => Error(self.read_line_text())
    b':' => Integer(self.read_line_int())
    b',' => resp_parse_double(self.read_line_text())
    b'(' => BigNumber(self.read_line_text())
    b'#' => Boolean(self.read_bool())
    b'_' => {
      self.expect_crlf()
      Null
    }
    b'$' => self.read_bulk(false)
    b'!' => self.read_bulk(true)
    b'=' => self.read_verbatim()
    b'*' => {
      let count = self.read_count()
      if count < 0 {
        Null
      } else {
        Array(self.read_elems(count, depth + 1))
      }
    }
    b'~' => RespSet(self.read_elems(self.read_count(), depth + 1))
    b'>' => Push(self.read_elems(self.read_count(), depth + 1))
    b'%' => RespMap(self.read_map(depth + 1))
    _ => raise RespError("unknown RESP marker 0x" + marker.to_int().to_string())
  }
}

///|
fn RespReader::next_byte(self : RespReader) -> Byte raise RespError {
  if self.pos >= self.data.length() {
    raise RespError("unexpected end of RESP input")
  }
  let b = self.data[self.pos]
  self.pos += 1
  b
}

///|
fn RespReader::read_line(self : RespReader) -> BytesView raise RespError {
  let start = self.pos
  let n = self.data.length()
  for i = start; i < n - 1; i = i + 1 {
    if self.data[i] == b'\r' && self.data[i + 1] == b'\n' {
      let line = self.data[start:i]
      self.pos = i + 2
      return line
    }
  }
  raise RespError("RESP line not terminated by CRLF")
}

///|
fn RespReader::read_line_text(self : RespReader) -> String raise RespError {
  @utf8.decode_lossy(self.read_line())
}

///|
fn RespReader::read_line_int(self : RespReader) -> Int64 raise RespError {
  let text = self.read_line_text()
  @string.parse_int64(text) catch {
    _ => raise RespError("invalid RESP integer: " + text)
  }
}

///|
fn RespReader::read_bool(self : RespReader) -> Bool raise RespError {
  let text = self.read_line_text()
  match text {
    "t" => true
    "f" => false
    _ => raise RespError("invalid RESP boolean: " + text)
  }
}

///|
fn RespReader::read_bulk(
  self : RespReader,
  is_error : Bool,
) -> RespValue raise RespError {
  let raw_len = self.read_line_int()
  if raw_len < 0 {
    return Null
  }
  if raw_len > self.limits.max_bulk.to_int64() {
    raise Exceeded(
      "RESP bulk length " +
      raw_len.to_string() +
      " exceeds limit " +
      self.limits.max_bulk.to_string(),
    )
  }
  let len = raw_len.to_int()
  let body = self.take(len)
  self.expect_crlf()
  if is_error {
    BulkError(@utf8.decode_lossy(body[:]))
  } else {
    BulkString(body)
  }
}

///|
fn RespReader::read_verbatim(self : RespReader) -> RespValue raise RespError {
  let raw_len = self.read_line_int()
  if raw_len < 4 {
    raise RespError("verbatim string too short")
  }
  if raw_len > self.limits.max_bulk.to_int64() {
    raise Exceeded(
      "RESP verbatim length " +
      raw_len.to_string() +
      " exceeds limit " +
      self.limits.max_bulk.to_string(),
    )
  }
  let len = raw_len.to_int()
  let body = self.take(len)
  self.expect_crlf()
  let fmt = @utf8.decode_lossy(body[0:3])
  VerbatimString(fmt, body[4:len].to_owned())
}

///|
fn RespReader::read_count(self : RespReader) -> Int32 raise RespError {
  let raw = self.read_line_int()
  if raw > self.limits.max_elems.to_int64() {
    raise Exceeded(
      "RESP container count " +
      raw.to_string() +
      " exceeds limit " +
      self.limits.max_elems.to_string(),
    )
  }
  raw.to_int()
}

///|
fn RespReader::read_elems(
  self : RespReader,
  count : Int32,
  depth : Int32,
) -> Array[RespValue] raise RespError {
  let out : Array[RespValue] = []
  if count <= 0 {
    return out
  }
  for _i = 0; _i < count; _i = _i + 1 {
    out.push(self.read_depth(depth))
  }
  out
}

///|
fn RespReader::read_map(
  self : RespReader,
  depth : Int32,
) -> Array[(RespValue, RespValue)] raise RespError {
  let count = self.read_count()
  let out : Array[(RespValue, RespValue)] = []
  if count <= 0 {
    return out
  }
  for _i = 0; _i < count; _i = _i + 1 {
    let key = self.read_depth(depth)
    let value = self.read_depth(depth)
    out.push((key, value))
  }
  out
}

///|
fn RespReader::take(self : RespReader, n : Int32) -> Bytes raise RespError {
  if self.pos + n > self.data.length() {
    raise RespError("RESP bulk length exceeds available bytes")
  }
  let body = self.data[self.pos:self.pos + n].to_owned()
  self.pos += n
  body
}

///|
fn RespReader::expect_crlf(self : RespReader) -> Unit raise RespError {
  if self.pos + 2 > self.data.length() ||
    self.data[self.pos] != b'\r' ||
    self.data[self.pos + 1] != b'\n' {
    raise RespError("expected CRLF")
  }
  self.pos += 2
}

///|
fn resp_parse_double(text : String) -> RespValue raise RespError {
  let value = match text {
    "inf" => @double.infinity
    "+inf" => @double.infinity
    "-inf" => @double.neg_infinity
    "nan" => @double.not_a_number
    _ =>
      @string.parse_double(text) catch {
        _ => raise RespError("invalid RESP double: " + text)
      }
  }
  Double(value)
}
