///|
test "RespStreamDecoder decodes nested RESP3 frame 1 byte at a time" {
  let frame = @resp.Push([
    @resp.BulkString(b"invalidate"),
    @resp.Array([
      @resp.SimpleString("ok"),
      @resp.Integer(42L),
      @resp.RespMap([(@resp.BulkString(b"k"), @resp.Boolean(true))]),
      @resp.RespSet([@resp.BulkString(b"a"), @resp.Null]),
    ]),
  ])
  let wire = frame.encode()
  let dec = @resp.RespStreamDecoder::new()
  let out : Array[@resp.RespValue] = []
  for i = 0; i < wire.length(); i = i + 1 {
    dec.feed(wire[i:i + 1])
    match dec.next() {
      Some(v) => out.push(v)
      None => ()
    }
  }
  assert_eq(out.length(), 1)
  assert_eq(out[0], frame)
  assert_eq(dec.buffered(), 0)
}

///|
test "RespStreamDecoder rejects oversized bulk, count, and depth with Exceeded" {
  let lim = @resp.FrameLimits::resolve(max_bulk=8, max_elems=4, max_depth=2)
  let dec1 = @resp.RespStreamDecoder::new(limits=lim)
  dec1.feed(b"$999999\r\n")
  let mut hit1 = false
  ignore(dec1.next()) catch {
    @resp.Exceeded(_) => hit1 = true
    _ => ()
  }
  assert_true(hit1)

  let dec2 = @resp.RespStreamDecoder::new(limits=lim)
  dec2.feed(b"*10\r\n")
  let mut hit2 = false
  ignore(dec2.next()) catch {
    @resp.Exceeded(_) => hit2 = true
    _ => ()
  }
  assert_true(hit2)

  let dec3 = @resp.RespStreamDecoder::new(limits=lim)
  dec3.feed(b"*1\r\n*1\r\n*1\r\n*1\r\n:1\r\n")
  let mut hit3 = false
  ignore(dec3.next()) catch {
    @resp.Exceeded(_) => hit3 = true
    _ => ()
  }
  assert_true(hit3)
}

///|
test "RespError classifies Exceeded vs Refused for moonward" {
  assert_eq(@resp.Exceeded("too big").error_class(), @moonward.Exceeded)
  assert_eq(@resp.RespError("bad").error_class(), @moonward.Refused)
}

///|
test "RespValue::decode_view decodes slice without copy" {
  let raw = b"xxx:123\r\nyyy"
  let val = @resp.RespValue::decode_view(raw[3:9])
  assert_eq(val, @resp.Integer(123L))
}
