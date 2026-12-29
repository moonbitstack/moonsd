// RESP wire encoder for values and commands.

///|
/// Encode a value back to its RESP wire form. Every type that decodes also encodes, so
/// a value round-trips through bytes unchanged.
pub fn RespValue::encode(self : RespValue) -> Bytes {
  let buf = Buffer()
  self.encode_into(buf)
  buf.to_bytes()
}

///|
/// Append a value's RESP wire form to `buf`.
pub fn RespValue::encode_into(self : RespValue, buf : Buffer) -> Unit {
  match self {
    SimpleString(s) => {
      buf.write_byte(b'+')
      buf.write_bytesview(@utf8.encode(s))
      resp_write_crlf(buf)
    }
    Error(s) => {
      buf.write_byte(b'-')
      buf.write_bytesview(@utf8.encode(s))
      resp_write_crlf(buf)
    }
    Integer(n) => {
      buf.write_byte(b':')
      resp_write_int(buf, n)
    }
    BulkString(b) => {
      buf.write_byte(b'$')
      resp_write_int(buf, b.length().to_int64())
      buf.write_bytesview(b)
      resp_write_crlf(buf)
    }
    Null => buf.write_bytesview(b"_\r\n")
    Array(items) => {
      buf.write_byte(b'*')
      resp_write_int(buf, items.length().to_int64())
      for item in items {
        item.encode_into(buf)
      }
    }
    Boolean(b) => buf.write_bytesview(if b { b"#t\r\n" } else { b"#f\r\n" })
    Double(d) => {
      buf.write_byte(b',')
      buf.write_bytesview(@utf8.encode(encode_double(d)))
      resp_write_crlf(buf)
    }
    BigNumber(s) => {
      buf.write_byte(b'(')
      buf.write_bytesview(@utf8.encode(s))
      resp_write_crlf(buf)
    }
    BulkError(s) => {
      buf.write_byte(b'!')
      resp_write_int(buf, s.length().to_int64())
      buf.write_bytesview(@utf8.encode(s))
      resp_write_crlf(buf)
    }
    VerbatimString(fmt, body) => {
      buf.write_byte(b'=')
      let encoded = @utf8.encode(fmt) + b":" + body
      resp_write_int(buf, encoded.length().to_int64())
      buf.write_bytesview(encoded)
      resp_write_crlf(buf)
    }
    RespMap(pairs) => {
      buf.write_byte(b'%')
      resp_write_int(buf, pairs.length().to_int64())
      for (k, v) in pairs {
        k.encode_into(buf)
        v.encode_into(buf)
      }
    }
    RespSet(items) => {
      buf.write_byte(b'~')
      resp_write_int(buf, items.length().to_int64())
      for item in items {
        item.encode_into(buf)
      }
    }
    Push(items) => {
      buf.write_byte(b'>')
      resp_write_int(buf, items.length().to_int64())
      for item in items {
        item.encode_into(buf)
      }
    }
  }
}

///|
/// Encode a command as the client frame redis expects: an array of bulk strings, one
/// per argument (`*<n>\r\n$<len>\r\n<arg>\r\n`...). Arguments are raw bytes, so binary
/// keys and values round-trip unchanged.
pub fn resp_encode_command(args : Array[Bytes]) -> Bytes {
  let buf = Buffer()
  buf.write_byte(b'*')
  resp_write_int(buf, args.length().to_int64())
  for arg in args {
    buf.write_byte(b'$')
    resp_write_int(buf, arg.length().to_int64())
    buf.write_bytesview(arg)
    resp_write_crlf(buf)
  }
  buf.to_bytes()
}

///|
/// Encode a command given string arguments (the common case — command names and keys
/// are text), UTF-8 encoding each.
pub fn resp_command(args : Array[String]) -> Bytes {
  resp_encode_command(args.map(a => @utf8.encode(a)))
}

///|
/// Render a double as the RESP3 wire spelling: `inf` / `-inf` / `nan` for the special
/// values, otherwise its decimal text.
fn encode_double(d : Double) -> String {
  if d != d {
    return "nan"
  }
  if d == @double.infinity {
    return "inf"
  }
  if d == @double.neg_infinity {
    return "-inf"
  }
  d.to_string()
}

///|
/// Append a signed decimal integer to `buf`.
fn resp_write_int(buf : Buffer, n : Int64) -> Unit {
  buf.write_bytesview(@utf8.encode(n.to_string()))
  resp_write_crlf(buf)
}

///|
/// Append a CRLF to `buf`.
fn resp_write_crlf(buf : Buffer) -> Unit {
  buf.write_byte(b'\r')
  buf.write_byte(b'\n')
}
