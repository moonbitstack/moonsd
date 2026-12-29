// etcd serves the same messages over a second transport: its HTTP/JSON gateway,
// where a message is a JSON object named the way the .proto names its fields, with
// 64-bit integers as decimal strings, `bytes` as standard base64, and enumerations
// by name (https://protobuf.dev/programming-guides/json/). The tables in
// `gateway_fields*.mbt` describe each message once; this file walks the protobuf
// wire form with them in either direction, so requests and replies share one
// description and neither can drift from the other.

///|
/// How a field appears in the gateway's JSON, which is also how to read it off the
/// wire: a scalar maps to a JSON type, a message to its own name, an enumeration to
/// its names indexed by number.
priv enum FieldKind {
  Str
  Bytes
  Bool
  Int64
  UInt32
  UInt64
  Enum(Array[String])
  Message(String)
  Rep(FieldKind)
}

///|
/// One field of a message: the number it carries on the wire and the name it
/// carries in the JSON. `presence` marks the arms of a oneof, which are written
/// even when they hold the default value — otherwise the arm would not be selected.
priv struct JsonField {
  number : Int32
  name : String
  kind : FieldKind
  presence : Bool
}

///|
/// A body the gateway cannot frame. The code is the one the gateway would have
/// answered with for the same input: 3 for a request it cannot read, 13 for a reply
/// that does not decode.

///|
pub(all) suberror GatewayError {
  Fault(code~ : Int32, message~ : String)
}

///|
fn gateway_error(code : Int32, message : String) -> GatewayError {
  GatewayError::Fault(code~, message~)
}

///|
/// The protobuf wire reader with its failures turned into gateway errors, so the
/// read side below raises one error type and says nothing about who broke the bytes.
priv struct WireReader {
  inner : @proto.Reader
}

///|
fn WireReader::new(bytes : Bytes) -> WireReader {
  { inner: @proto.Reader::new(bytes), }
}

///|
fn WireReader::eof(self : WireReader) -> Bool {
  self.inner.eof()
}

///|
fn WireReader::tag(
  self : WireReader,
) -> (Int32, @proto.WireType) raise GatewayError {
  self.inner.read_tag() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::skip(
  self : WireReader,
  wire : @proto.WireType,
) -> Unit raise GatewayError {
  self.inner.skip(wire) catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::string(self : WireReader) -> String raise GatewayError {
  self.inner.read_string() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::bytes(self : WireReader) -> Bytes raise GatewayError {
  self.inner.read_bytes() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::block(self : WireReader) -> Bytes raise GatewayError {
  self.inner.read_len_delim() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::flag(self : WireReader) -> Bool raise GatewayError {
  self.inner.read_bool() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::int32(self : WireReader) -> Int32 raise GatewayError {
  self.inner.read_int32() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::int64(self : WireReader) -> Int64 raise GatewayError {
  self.inner.read_int64() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::uint32(self : WireReader) -> UInt32 raise GatewayError {
  self.inner.read_uint32() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::uint64(self : WireReader) -> UInt64 raise GatewayError {
  self.inner.read_uint64() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
fn WireReader::varint(self : WireReader) -> UInt64 raise GatewayError {
  self.inner.read_varint() catch {
    _ => raise gateway_error(13, "gateway: the reply is not protobuf wire")
  }
}

///|
/// The field numbered `number`, if this message has one.
fn field_at(fields : Array[JsonField], number : Int32) -> JsonField? {
  for field in fields {
    if field.number == number {
      return Some(field)
    }
  }
  None
}

///|
/// One message in the gateway's JSON, from its protobuf wire form.
pub fn message_json(message : String, wire : Bytes) -> Json raise GatewayError {
  let fields = gateway_fields(message)
  let values : Map[String, Json] = Map([])
  let lists : Map[String, Array[Json]] = Map([])
  let reader = WireReader::new(wire)
  while !reader.eof() {
    let (number, wire_type) = reader.tag()
    match field_at(fields, number) {
      None => reader.skip(wire_type)
      Some(field) =>
        match field.kind {
          Rep(item) => {
            let items = match lists.get(field.name) {
              Some(items) => items
              None => {
                let items : Array[Json] = []
                lists.set(field.name, items)
                items
              }
            }
            append_values(item, reader, wire_type, items)
          }
          kind => values.set(field.name, read_value(kind, reader))
        }
    }
  }
  let object : Map[String, Json] = Map([])
  for field in fields {
    match values.get(field.name) {
      Some(value) => object.set(field.name, value)
      None =>
        match lists.get(field.name) {
          Some(items) =>
            if items.length() > 0 {
              object.set(field.name, Json::array(items))
            }
          None => ()
        }
    }
  }
  Json::object(object)
}

///|
/// Append the value of one repetition of a repeated field. A repeated scalar arrives
/// packed from a conforming encoder, and etcd's own are; an unpacked one is read too.
fn append_values(
  item : FieldKind,
  reader : WireReader,
  wire_type : @proto.WireType,
  items : Array[Json],
) -> Unit raise GatewayError {
  match wire_type {
    LengthDelimited =>
      match item {
        Int64 | UInt32 | UInt64 | Bool | Enum(_) => {
          let packed = WireReader::new(reader.block())
          while !packed.eof() {
            items.push(read_packed(item, packed))
          }
        }
        _ => items.push(read_value(item, reader))
      }
    _ => items.push(read_value(item, reader))
  }
}

///|
/// One element of a packed repeated scalar.
fn read_packed(
  item : FieldKind,
  reader : WireReader,
) -> Json raise GatewayError {
  match item {
    Int64 => Json::string(reader.int64().to_string())
    UInt32 => Json::number(reader.uint32().to_double())
    UInt64 => Json::string(reader.uint64().to_string())
    Bool => Json::boolean(reader.varint() != 0UL)
    Enum(names) => Json::string(enum_name(names, reader.int32()))
    _ => raise gateway_error(13, "gateway: packed field is not a scalar")
  }
}

///|
/// One value of a field.
fn read_value(kind : FieldKind, reader : WireReader) -> Json raise GatewayError {
  match kind {
    Str => Json::string(reader.string())
    Bytes => Json::string(@base64.encode(reader.bytes()[:]))
    Bool => Json::boolean(reader.flag())
    Int64 => Json::string(reader.int64().to_string())
    UInt32 => {
      let n = reader.uint32()
      Json::number(n.to_double(), repr=n.to_string())
    }
    UInt64 => Json::string(reader.uint64().to_string())
    Enum(names) => Json::string(enum_name(names, reader.int32()))
    Message(name) => message_json(name, reader.block())
    Rep(_) => raise gateway_error(13, "gateway: a repetition reads one value")
  }
}

///|
/// The name of an enumeration value. A number the table does not know stays a
/// number, which is what the JSON mapping does for unknown values.
fn enum_name(names : Array[String], number : Int32) -> String {
  if number >= 0 && number < names.length() {
    names[number]
  } else {
    number.to_string()
  }
}
