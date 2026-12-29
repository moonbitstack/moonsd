// HTTP/JSON gateway decoder: JSON -> protobuf wire bytes.

///|
/// The wire form of one message, from its gateway JSON.
pub fn message_wire(message : String, json : Json) -> Bytes raise GatewayError {
  let fields = gateway_fields(message)
  let object = match json {
    Object(entries) => entries
    _ =>
      raise gateway_error(
        3,
        "gateway: " + message + " is expected as an object",
      )
  }
  let writer = @proto.Writer::new()
  for field in fields {
    match object.get(field.name) {
      None => ()
      Some(Null) => ()
      Some(value) =>
        match field.kind {
          Rep(item) =>
            match value {
              Array(items) =>
                for element in items {
                  write_value(writer, field, item, element)
                }
              _ =>
                raise gateway_error(
                  3,
                  "gateway: " +
                  message +
                  "." +
                  field.name +
                  " is expected as an array",
                )
            }
          kind => write_value(writer, field, kind, value)
        }
    }
  }
  writer.to_bytes()
}

///|
/// Write one value of a field into the message being built. A scalar holding the
/// default is left out, as every protobuf encoder does, unless the field is an arm
/// of a oneof — there the arm has to be present to be selected.
fn write_value(
  writer : @proto.Writer,
  field : JsonField,
  kind : FieldKind,
  value : Json,
) -> Unit raise GatewayError {
  match kind {
    Str => {
      let text = text_of(value, field.name)
      if field.presence || text != "" {
        writer.string_(field.number, text)
      }
    }
    Bytes => {
      let raw = bytes_of(value, field.name)
      if field.presence || raw.length() > 0 {
        writer.bytes_(field.number, raw)
      }
    }
    Bool => {
      let flag = match value {
        True => true
        False => false
        _ =>
          raise gateway_error(
            3,
            "gateway: " + field.name + " is expected as a bool",
          )
      }
      if field.presence || flag {
        writer.bool_(field.number, flag)
      }
    }
    Int64 => {
      let n = int64_of(value, field.name)
      if field.presence || n != 0L {
        writer.int64(field.number, n)
      }
    }
    UInt32 => {
      let n = uint64_of(value, field.name).to_uint()
      if field.presence || n != 0U {
        writer.uint32(field.number, n)
      }
    }
    UInt64 => {
      let n = uint64_of(value, field.name)
      if field.presence || n != 0UL {
        writer.uint64(field.number, n)
      }
    }
    Enum(names) => {
      let n = enum_number(names, value, field.name)
      if field.presence || n != 0 {
        writer.enum_(field.number, n)
      }
    }
    Message(name) => writer.message_(field.number, message_wire(name, value))
    Rep(_) => raise gateway_error(3, "gateway: a repetition writes one value")
  }
}

///|
/// A string value.
fn text_of(value : Json, field : String) -> String raise GatewayError {
  match value {
    String(text) => text
    _ =>
      raise gateway_error(3, "gateway: " + field + " is expected as a string")
  }
}

///|
/// A `bytes` value: standard base64, padded, as the JSON mapping requires.
fn bytes_of(value : Json, field : String) -> Bytes raise GatewayError {
  let text = text_of(value, field)
  if text == "" {
    return b""
  }
  @base64.decode(text[:]) catch {
    _ => raise gateway_error(3, "gateway: " + field + " is not base64")
  }
}

///|
/// The decimal text of a 64-bit value: the JSON mapping writes it as a string and an
/// encoder that writes a number instead is accepted too. `Double` cannot hold every
/// 64-bit value, so the text comes from the JSON literal rather than from a number
/// parsed out of it.
fn decimal_of(value : Json, field : String) -> String raise GatewayError {
  match value {
    String(text) => text
    Number(_, ..) => Json::stringify(value)
    _ =>
      raise gateway_error(3, "gateway: " + field + " is expected as a number")
  }
}

///|
fn int64_of(value : Json, field : String) -> Int64 raise GatewayError {
  let (negative, magnitude) = parse_digits(
    decimal_of(value, field),
    field,
    true,
  )
  let magnitude = magnitude.reinterpret_as_int64()
  if negative {
    0L - magnitude
  } else {
    magnitude
  }
}

///|
fn uint64_of(value : Json, field : String) -> UInt64 raise GatewayError {
  parse_digits(decimal_of(value, field), field, false).1
}

///|
/// The sign and magnitude of a decimal integer, refusing a value wider than the
/// field: a lease id or a revision that silently changes is worse than a failed call.
/// An `int64` reaches 2^63 either way and a `uint64` reaches 2^64 - 1.
fn parse_digits(
  text : String,
  field : String,
  signed : Bool,
) -> (Bool, UInt64) raise GatewayError {
  let digits = text.to_array()
  let mut i = 0
  let mut negative = false
  if i < digits.length() {
    let first = digits[i].to_int()
    if first == 45 || first == 43 {
      guard signed else {
        raise gateway_error(3, "gateway: " + field + " is not negative")
      }
      negative = first == 45
      i = i + 1
    }
  }
  guard i < digits.length() else {
    raise gateway_error(3, "gateway: " + field + " has no digits")
  }
  let limit : UInt64 = if !signed {
    18446744073709551615UL
  } else if negative {
    9223372036854775808UL
  } else {
    9223372036854775807UL
  }
  let width = if signed { "64 bits of a signed integer" } else { "64 bits" }
  let mut magnitude = 0UL
  while i < digits.length() {
    let digit = digits[i].to_int()
    guard digit >= 48 && digit <= 57 else {
      raise gateway_error(3, "gateway: " + field + " is not decimal")
    }
    magnitude = magnitude * 10UL + (digit - 48).to_uint64()
    guard magnitude <= limit else {
      raise gateway_error(3, "gateway: " + field + " overflows " + width)
    }
    i = i + 1
  }
  (negative, magnitude)
}

///|
/// The number of an enumeration value: its name, or a number for a value the table
/// does not name.
fn enum_number(
  names : Array[String],
  value : Json,
  field : String,
) -> Int32 raise GatewayError {
  match value {
    String(text) => {
      for i = 0; i < names.length(); i = i + 1 {
        if names[i] == text {
          return i
        }
      }
      int64_of(Json::string(text), field).to_int()
    }
    _ => int64_of(value, field).to_int()
  }
}
