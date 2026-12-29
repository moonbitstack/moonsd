// The Maintenance service (`etcdserverpb`): cluster health, alarms, defragmentation,
// hashing, snapshots, leadership moves, and version downgrade. Field numbers follow
// etcd's `rpc.proto`.

///|
/// What an `AlarmRequest` does (`etcdserverpb.AlarmRequest.AlarmAction`).
#derive(Eq)
pub(all) enum AlarmAction {
  Get = 0
  Activate = 1
  Deactivate = 2
}

///|
pub extend AlarmAction with Eq::{not_equal, equal}

///|
pub fn AlarmAction::to_int(self : AlarmAction) -> Int32 {
  match self {
    Get => 0
    Activate => 1
    Deactivate => 2
  }
}

///|
pub fn AlarmAction::from_int(n : Int32) -> AlarmAction {
  if n == 1 {
    Activate
  } else if n == 2 {
    Deactivate
  } else {
    Get
  }
}

///|
/// The kind of alarm (`etcdserverpb.Alarm.Type`).
#derive(Eq)
pub(all) enum AlarmType {
  None = 0
  Nospace = 1
  Corrupt = 2
}

///|
pub extend AlarmType with Eq::{not_equal, equal}

///|
pub fn AlarmType::to_int(self : AlarmType) -> Int32 {
  match self {
    None => 0
    Nospace => 1
    Corrupt => 2
  }
}

///|
pub fn AlarmType::from_int(n : Int32) -> AlarmType {
  if n == 1 {
    Nospace
  } else if n == 2 {
    Corrupt
  } else {
    None
  }
}

///|
/// One raised alarm (`etcdserverpb.Alarm`).
#derive(Eq)
pub(all) struct Alarm {
  member_id : UInt64
  alarm : AlarmType
}

///|
pub extend Alarm with Eq::{not_equal, equal}

///|
pub fn Alarm::empty() -> Alarm {
  { member_id: 0, alarm: None, }
}

///|
pub fn Alarm::encode(self : Alarm) -> Bytes {
  let w = @proto.Writer::new()
  if self.member_id != 0 {
    w.uint64(1, self.member_id)
  }
  if self.alarm.to_int() != 0 {
    w.enum_(2, self.alarm.to_int())
  }
  w.to_bytes()
}

///|
pub fn Alarm::decode(data : Bytes) -> Alarm raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut a = Alarm::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) => a = { ..a, member_id: r.read_uint64(), }
      (2, Varint) => a = { ..a, alarm: AlarmType::from_int(r.read_int32()), }
      (_, wire) => r.skip(wire)
    }
  }
  a
}

///|
/// Query or raise an alarm (`etcdserverpb.AlarmRequest`).
#derive(Eq)
pub(all) struct AlarmRequest {
  action : AlarmAction
  member_id : UInt64
  alarm : AlarmType
}

///|
pub extend AlarmRequest with Eq::{not_equal, equal}

///|
pub fn AlarmRequest::empty() -> AlarmRequest {
  { action: Get, member_id: 0, alarm: None, }
}

///|
pub fn AlarmRequest::encode(self : AlarmRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.action.to_int() != 0 {
    w.enum_(1, self.action.to_int())
  }
  if self.member_id != 0 {
    w.uint64(2, self.member_id)
  }
  if self.alarm.to_int() != 0 {
    w.enum_(3, self.alarm.to_int())
  }
  w.to_bytes()
}

///|
pub fn AlarmRequest::decode(data : Bytes) -> AlarmRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = AlarmRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) =>
        req = { ..req, action: AlarmAction::from_int(r.read_int32()), }
      (2, Varint) => req = { ..req, member_id: r.read_uint64(), }
      (3, Varint) =>
        req = { ..req, alarm: AlarmType::from_int(r.read_int32()), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn AlarmResponse::empty() -> AlarmResponse {
  { header: ResponseHeader::empty(), alarms: [], }
}

///|
/// The alarm state (`etcdserverpb.AlarmResponse`): a repeated list of alarms, each a
/// `memberID` and an `AlarmType`.
#derive(Eq)
pub(all) struct AlarmResponse {
  header : ResponseHeader
  alarms : Array[Alarm]
}

///|
pub extend AlarmResponse with Eq::{not_equal, equal}

///|
pub fn AlarmResponse::encode(self : AlarmResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  for a in self.alarms {
    w.message_(2, a.encode())
  }
  w.to_bytes()
}

///|
pub fn AlarmResponse::decode(
  data : Bytes,
) -> AlarmResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut header = ResponseHeader::empty()
  let alarms : Array[Alarm] = []
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) => header = ResponseHeader::decode(r.read_bytes())
      (2, LengthDelimited) => alarms.push(Alarm::decode(r.read_bytes()))
      (_, wire) => r.skip(wire)
    }
  }
  { header, alarms, }
}

///|
/// The downgrade step to take (`etcdserverpb.DowngradeRequest.DowngradeAction`).
#derive(Eq)
pub(all) enum DowngradeAction {
  Validate = 0
  Download = 1
  Cancel = 2
}

///|
pub extend DowngradeAction with Eq::{not_equal, equal}

///|
pub fn DowngradeAction::to_int(self : DowngradeAction) -> Int32 {
  match self {
    Validate => 0
    Download => 1
    Cancel => 2
  }
}

///|
pub fn DowngradeAction::from_int(n : Int32) -> DowngradeAction {
  if n == 1 {
    Download
  } else if n == 2 {
    Cancel
  } else {
    Validate
  }
}

///|
/// Start or cancel a cluster version downgrade (`etcdserverpb.DowngradeRequest`).
#derive(Eq)
pub(all) struct DowngradeRequest {
  action : DowngradeAction
  version : String
}

///|
pub extend DowngradeRequest with Eq::{not_equal, equal}

///|
pub fn DowngradeRequest::empty() -> DowngradeRequest {
  { action: Validate, version: "", }
}

///|
pub fn DowngradeRequest::encode(self : DowngradeRequest) -> Bytes {
  let w = @proto.Writer::new()
  if self.action.to_int() != 0 {
    w.enum_(1, self.action.to_int())
  }
  if self.version.length() > 0 {
    w.string_(2, self.version)
  }
  w.to_bytes()
}

///|
pub fn DowngradeRequest::decode(
  data : Bytes,
) -> DowngradeRequest raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut req = DowngradeRequest::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, Varint) =>
        req = { ..req, action: DowngradeAction::from_int(r.read_int32()), }
      (2, LengthDelimited) => req = { ..req, version: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  req
}

///|
pub fn DowngradeResponse::empty() -> DowngradeResponse {
  { header: ResponseHeader::empty(), version: "", }
}

///|
/// Downgrade state (`etcdserverpb.DowngradeResponse`).
#derive(Eq)
pub(all) struct DowngradeResponse {
  header : ResponseHeader
  version : String
}

///|
pub extend DowngradeResponse with Eq::{not_equal, equal}

///|
pub fn DowngradeResponse::encode(self : DowngradeResponse) -> Bytes {
  let w = @proto.Writer::new()
  if self.header != ResponseHeader::empty() {
    w.message_(1, self.header.encode())
  }
  if self.version.length() > 0 {
    w.string_(2, self.version)
  }
  w.to_bytes()
}

///|
pub fn DowngradeResponse::decode(
  data : Bytes,
) -> DowngradeResponse raise @proto.Refused {
  let r = @proto.Reader::new(data)
  let mut resp = DowngradeResponse::empty()
  while !r.eof() {
    match r.read_tag() {
      (1, LengthDelimited) =>
        resp = { ..resp, header: ResponseHeader::decode(r.read_bytes()), }
      (2, LengthDelimited) => resp = { ..resp, version: r.read_string(), }
      (_, wire) => r.skip(wire)
    }
  }
  resp
}
