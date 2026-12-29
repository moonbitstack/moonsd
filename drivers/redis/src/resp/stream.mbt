// Incremental RESP2/RESP3 streaming decoder across arbitrary chunk boundaries.
// Checks `FrameLimits` before allocating bulk payloads or nested containers so a
// malicious or corrupt length prefix trips `Exceeded` immediately.

///|
/// Stateful incremental decoder that accepts arbitrary byte slices (including 1-byte
/// chunks) and yields complete `RespValue` frames in FIFO order.
pub struct RespStreamDecoder {
  mut buf : Bytes
  mut pos : Int32
  limits : FrameLimits
}

///|
/// A new streaming decoder enforcing `limits`.
pub fn RespStreamDecoder::new(
  limits~ : FrameLimits = frame_default,
) -> RespStreamDecoder {
  { buf: b"", pos: 0, limits, }
}

///|
/// Append incoming wire bytes to the decoder buffer.
pub fn RespStreamDecoder::feed(
  self : RespStreamDecoder,
  chunk : BytesView,
) -> Unit {
  if chunk.length() == 0 {
    return
  }
  let combined = @buffer.Buffer()
  if self.pos < self.buf.length() {
    combined.write_bytesview(self.buf[self.pos:])
  }
  combined.write_bytesview(chunk)
  self.buf = combined.to_bytes()
  self.pos = 0
}

///|
/// Number of unread bytes currently buffered.
pub fn RespStreamDecoder::buffered(self : RespStreamDecoder) -> Int32 {
  self.buf.length() - self.pos
}

///|
/// Discard all buffered bytes.
pub fn RespStreamDecoder::reset(self : RespStreamDecoder) -> Unit {
  self.buf = b""
  self.pos = 0
}

///|
/// Attempt to decode the next complete RESP value. Returns `None` when more bytes are
/// needed (without losing buffered progress). Raises `Exceeded` immediately on quota
/// violations or `RespError` on invalid framing.
pub fn RespStreamDecoder::next(
  self : RespStreamDecoder,
) -> RespValue? raise RespError {
  if self.pos >= self.buf.length() {
    return None
  }
  let view = self.buf[self.pos:]
  match scan_complete(view, 0, 0, self.limits) {
    None => None
    Some(end) => {
      let reader = RespReader::from_view(view[:end], limits=self.limits)
      let value = reader.read()
      self.pos += end
      if self.pos == self.buf.length() {
        self.buf = b""
        self.pos = 0
      } else if self.pos >= 4096 && self.pos * 2 >= self.buf.length() {
        self.buf = self.buf[self.pos:].to_owned()
        self.pos = 0
      }
      Some(value)
    }
  }
}

///|
/// Probe whether a full RESP value starting at `start` is present in `data`, returning
/// its exclusive end offset or `None` if more bytes are needed. Enforces `limits`
/// immediately on headers so oversized frames fail before the full body arrives.
fn scan_complete(
  data : BytesView,
  start : Int32,
  depth : Int32,
  limits : FrameLimits,
) -> Int32? raise RespError {
  if depth > limits.max_depth {
    raise Exceeded(
      "RESP nesting depth exceeds limit " + limits.max_depth.to_string(),
    )
  }
  if start >= data.length() {
    return None
  }
  let marker = data[start]
  match marker {
    b'+' | b'-' | b':' | b',' | b'(' | b'#' => scan_line_end(data, start + 1)
    b'_' =>
      if start + 3 > data.length() {
        None
      } else if data[start + 1] != b'\r' || data[start + 2] != b'\n' {
        raise RespError("expected CRLF")
      } else {
        Some(start + 3)
      }
    b'$' | b'!' | b'=' => {
      guard scan_line_end(data, start + 1) is Some(line_end) else {
        return None
      }
      let len_text = @utf8.decode_lossy(data[start + 1:line_end - 2])
      let raw_len = @string.parse_int64(len_text) catch {
        _ => raise RespError("invalid RESP length: " + len_text)
      }
      if raw_len < 0 {
        return Some(line_end)
      }
      if raw_len > limits.max_bulk.to_int64() {
        raise Exceeded(
          "RESP bulk length " +
          raw_len.to_string() +
          " exceeds limit " +
          limits.max_bulk.to_string(),
        )
      }
      if marker == b'=' && raw_len < 4 {
        raise RespError("verbatim string too short")
      }
      let end = line_end + raw_len.to_int() + 2
      if end > data.length() {
        None
      } else if data[end - 2] != b'\r' || data[end - 1] != b'\n' {
        raise RespError("expected CRLF")
      } else {
        Some(end)
      }
    }
    b'*' | b'~' | b'>' | b'%' => {
      guard scan_line_end(data, start + 1) is Some(line_end) else {
        return None
      }
      let count_text = @utf8.decode_lossy(data[start + 1:line_end - 2])
      let raw_count = @string.parse_int64(count_text) catch {
        _ => raise RespError("invalid RESP count: " + count_text)
      }
      if raw_count < 0 {
        return Some(line_end)
      }
      if raw_count > limits.max_elems.to_int64() {
        raise Exceeded(
          "RESP container count " +
          raw_count.to_string() +
          " exceeds limit " +
          limits.max_elems.to_string(),
        )
      }
      let items = if marker == b'%' {
        raw_count.to_int() * 2
      } else {
        raw_count.to_int()
      }
      let mut cursor = line_end
      for _i = 0; _i < items; _i = _i + 1 {
        match scan_complete(data, cursor, depth + 1, limits) {
          Some(next_pos) => cursor = next_pos
          None => return None
        }
      }
      Some(cursor)
    }
    _ => raise RespError("unknown RESP marker 0x" + marker.to_int().to_string())
  }
}

///|
fn scan_line_end(data : BytesView, start : Int32) -> Int32? {
  let n = data.length()
  for i = start; i < n - 1; i = i + 1 {
    if data[i] == b'\r' && data[i + 1] == b'\n' {
      return Some(i + 2)
    }
  }
  None
}
