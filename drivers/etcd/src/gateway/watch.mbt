// Watch message field table for the HTTP/JSON gateway.

///|
fn watch_message_fields(name : String) -> Array[JsonField]? {
  match name {
    "WatchRequest" =>
      Some([
        {
          number: 1,
          name: "create_request",
          kind: Message("WatchCreateRequest"),
          presence: true,
        },
        {
          number: 2,
          name: "cancel_request",
          kind: Message("WatchCancelRequest"),
          presence: true,
        },
        {
          number: 3,
          name: "progress_request",
          kind: Message("WatchProgressRequest"),
          presence: true,
        },
      ])
    "WatchCreateRequest" =>
      Some([
        { number: 1, name: "key", kind: Bytes, presence: false, },
        { number: 2, name: "range_end", kind: Bytes, presence: false, },
        { number: 3, name: "start_revision", kind: Int64, presence: false, },
        { number: 4, name: "progress_notify", kind: Bool, presence: false, },
        {
          number: 5,
          name: "filters",
          kind: Rep(Enum(["NOPUT", "NODELETE"])),
          presence: false,
        },
        { number: 6, name: "prev_kv", kind: Bool, presence: false, },
        { number: 7, name: "watch_id", kind: Int64, presence: false, },
        { number: 8, name: "fragment", kind: Bool, presence: false, },
      ])
    "WatchCancelRequest" =>
      Some([{ number: 1, name: "watch_id", kind: Int64, presence: false, }])
    "WatchProgressRequest" => Some([])
    "WatchResponse" =>
      Some([
        {
          number: 1,
          name: "header",
          kind: Message("ResponseHeader"),
          presence: false,
        },
        { number: 2, name: "watch_id", kind: Int64, presence: false, },
        { number: 3, name: "created", kind: Bool, presence: false, },
        { number: 4, name: "canceled", kind: Bool, presence: false, },
        { number: 5, name: "compact_revision", kind: Int64, presence: false, },
        { number: 6, name: "cancel_reason", kind: Str, presence: false, },
        { number: 7, name: "fragment", kind: Bool, presence: false, },
        {
          number: 11,
          name: "events",
          kind: Rep(Message("Event")),
          presence: false,
        },
      ])
    _ => None
  }
}
