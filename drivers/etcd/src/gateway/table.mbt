// Message field table lookup for the HTTP/JSON gateway.

///|
fn gateway_fields(name : String) -> Array[JsonField] raise GatewayError {
  if kv_message_fields(name) is Some(fields) {
    return fields
  }
  if watch_message_fields(name) is Some(fields) {
    return fields
  }
  if admin_message_fields(name) is Some(fields) {
    return fields
  }
  if auth_message_fields(name) is Some(fields) {
    return fields
  }
  raise gateway_error(13, "gateway: no such message: " + name)
}
