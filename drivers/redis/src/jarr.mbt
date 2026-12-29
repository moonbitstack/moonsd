// RedisJSON numeric, string, array, object, and diagnostic commands.

///|
/// `JSON.NUMINCRBY key path value`: add `value` to each number at `path`, returning the new
/// values.
pub async fn Client::json_numincrby(
  self : Client,
  key : String,
  path : String,
  value : Double,
) -> Array[Double?] raise RedisError {
  path_numbers(
    self.command([
      b"JSON.NUMINCRBY",
      arg_string(key),
      arg_string(path),
      arg_double(value),
    ]),
  )
}

///|
/// `JSON.NUMMULTBY key path value`: multiply each number at `path` by `value`, returning
/// the new values.
pub async fn Client::json_nummultby(
  self : Client,
  key : String,
  path : String,
  value : Double,
) -> Array[Double?] raise RedisError {
  path_numbers(
    self.command([
      b"JSON.NUMMULTBY",
      arg_string(key),
      arg_string(path),
      arg_double(value),
    ]),
  )
}

///|
/// `JSON.STRAPPEND key [path] value`: append `value`, a JSON string, to each string at
/// `path`, returning the new lengths.
pub async fn Client::json_strappend(
  self : Client,
  key : String,
  path : String,
  value : String,
) -> Array[Int64?] raise RedisError {
  path_ints(
    self.command([
      b"JSON.STRAPPEND",
      arg_string(key),
      arg_string(path),
      arg_string(@moonjson.dumps(@json.Json::string(value))),
    ]),
  )
}

///|
/// `JSON.STRLEN key [path]`: the length of each string at `path`.
pub async fn Client::json_strlen(
  self : Client,
  key : String,
  path? : String,
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"JSON.STRLEN", arg_string(key)]
  push_arg(args, path.map(arg_string))
  path_ints(self.command(args))
}

///|
/// `JSON.ARRLEN key [path]`: the length of each array at `path`.
pub async fn Client::json_arrlen(
  self : Client,
  key : String,
  path? : String,
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"JSON.ARRLEN", arg_string(key)]
  push_arg(args, path.map(arg_string))
  path_ints(self.command(args))
}

///|
/// `JSON.ARRINDEX key path value [START start] [STOP stop]`: the first position of `value`
/// in each array at `path`, `-1` when absent.
pub async fn Client::json_arrindex(
  self : Client,
  key : String,
  path : String,
  value : @json.Json,
  start? : Int64,
  stop? : Int64,
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [
    b"JSON.ARRINDEX",
    arg_string(key),
    arg_string(path),
    arg_string(@moonjson.dumps(value)),
  ]
  push_some(args, b"START", start.map(arg_int64))
  push_some(args, b"STOP", stop.map(arg_int64))
  path_ints(self.command(args))
}

///|
/// `JSON.ARRAPPEND key path value [value ...]`: append the values to each array at `path`,
/// returning the new lengths.
pub async fn Client::json_arrappend(
  self : Client,
  key : String,
  path : String,
  values : Array[@json.Json],
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [
    b"JSON.ARRAPPEND",
    arg_string(key),
    arg_string(path),
  ]
  for value in values {
    args.push(arg_string(@moonjson.dumps(value)))
  }
  path_ints(self.command(args))
}

///|
/// `JSON.ARRINSERT key path index value [value ...]`: insert the values at `index` in each
/// array at `path`, returning the new lengths.
pub async fn Client::json_arrinsert(
  self : Client,
  key : String,
  path : String,
  index : Int64,
  values : Array[@json.Json],
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [
    b"JSON.ARRINSERT",
    arg_string(key),
    arg_string(path),
    arg_int64(index),
  ]
  for value in values {
    args.push(arg_string(@moonjson.dumps(value)))
  }
  path_ints(self.command(args))
}

///|
/// `JSON.ARRPOP key [path] [index]`: pop an element from each array at `path`, `index` -1
/// being the last, returning the popped values.
pub async fn Client::json_arrpop(
  self : Client,
  key : String,
  path : String,
  index? : Int64,
) -> Array[@json.Json?] raise RedisError {
  let args : Array[Bytes] = [b"JSON.ARRPOP", arg_string(key), arg_string(path)]
  push_arg(args, index.map(arg_int64))
  let out : Array[@json.Json?] = []
  for item in path_items(self.command(args)) {
    match item {
      @resp.Null => out.push(None)
      other => out.push(Some(json_reply_value(other)))
    }
  }
  out
}

///|
/// `JSON.ARRTRIM key path start stop`: trim each array at `path` to the inclusive range,
/// returning the new lengths.
pub async fn Client::json_arrtrim(
  self : Client,
  key : String,
  path : String,
  start : Int64,
  stop : Int64,
) -> Array[Int64?] raise RedisError {
  path_ints(
    self.command([
      b"JSON.ARRTRIM",
      arg_string(key),
      arg_string(path),
      arg_int64(start),
      arg_int64(stop),
    ]),
  )
}

///|
/// `JSON.OBJKEYS key [path]`: the member names of each object at `path`.
pub async fn Client::json_objkeys(
  self : Client,
  key : String,
  path? : String,
) -> Array[Array[String]?] raise RedisError {
  let args : Array[Bytes] = [b"JSON.OBJKEYS", arg_string(key)]
  push_arg(args, path.map(arg_string))
  let out : Array[Array[String]?] = []
  for item in path_items(self.command(args)) {
    match item {
      @resp.Null => out.push(None)
      other => out.push(Some(expect_text_list(other)))
    }
  }
  out
}

///|
/// `JSON.OBJLEN key [path]`: the number of members of each object at `path`.
pub async fn Client::json_objlen(
  self : Client,
  key : String,
  path? : String,
) -> Array[Int64?] raise RedisError {
  let args : Array[Bytes] = [b"JSON.OBJLEN", arg_string(key)]
  push_arg(args, path.map(arg_string))
  path_ints(self.command(args))
}

///|
/// `JSON.TOGGLE key path`: flip each boolean at `path`, returning the new values.
pub async fn Client::json_toggle(
  self : Client,
  key : String,
  path : String,
) -> Array[Bool?] raise RedisError {
  path_flags(self.command([b"JSON.TOGGLE", arg_string(key), arg_string(path)]))
}

///|
/// `JSON.CLEAR key [path]`: empty the arrays and objects at `path`, returning how many
/// values were cleared.
pub async fn Client::json_clear(
  self : Client,
  key : String,
  path? : String,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"JSON.CLEAR", arg_string(key)]
  push_arg(args, path.map(arg_string))
  expect_int64(self.command(args))
}

///|
/// `JSON.RESP key [path]`: the value as RESP itself, with `[` and `{` markers for arrays
/// and objects. It is the one JSON command whose reply is not a JSON document.
pub async fn Client::json_resp(
  self : Client,
  key : String,
  path? : String,
) -> @resp.RespValue raise RedisError {
  let args : Array[Bytes] = [b"JSON.RESP", arg_string(key)]
  push_arg(args, path.map(arg_string))
  self.command(args)
}

///|
/// `JSON.DEBUG MEMORY key [path]`: the bytes the value at `path` occupies.
pub async fn Client::json_debug_memory(
  self : Client,
  key : String,
  path? : String,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"JSON.DEBUG", b"MEMORY", arg_string(key)]
  push_arg(args, path.map(arg_string))
  expect_int64(self.command(args))
}
