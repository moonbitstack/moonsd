// RediSearch FT.AGGREGATE, cursors, and tag values.

///|
/// `FT.AGGREGATE index query [options]`: run the pipeline of loads, groupings, applies,
/// sorts and filters `options` describes over the matching documents.
pub async fn Client::ft_aggregate(
  self : Client,
  index : String,
  query : String,
  options? : AggregateOptions,
) -> AggregateResult raise RedisError {
  let options = options.unwrap_or(aggregate_default)
  let args : Array[Bytes] = [
    b"FT.AGGREGATE",
    arg_string(index),
    arg_string(query),
  ]
  if options.verbatim {
    args.push(b"VERBATIM")
  }
  if options.load.length() > 0 {
    args.push(b"LOAD")
    args.push(arg_int(options.load.length()))
    for field in options.load {
      args.push(arg_string(field))
    }
  }
  if options.group_by.length() > 0 {
    args.push(b"GROUPBY")
    args.push(arg_int(options.group_by.length()))
    for field in options.group_by {
      args.push(arg_string(field))
    }
    for reducer in options.reducers {
      args.push(b"REDUCE")
      args.push(arg_string(reducer.function))
      args.push(arg_int(reducer.args.length()))
      for arg in reducer.args {
        args.push(arg_string(arg))
      }
      push_some(args, b"AS", reducer.as_.map(arg_string))
    }
  }
  for (expression, name) in options.apply {
    args.push(b"APPLY")
    args.push(arg_string(expression))
    args.push(b"AS")
    args.push(arg_string(name))
  }
  if options.sort_by.length() > 0 {
    args.push(b"SORTBY")
    args.push(arg_int(options.sort_by.length() * 2))
    for sort in options.sort_by {
      args.push(arg_string(sort.field))
      args.push(if sort.ascending { b"ASC" } else { b"DESC" })
    }
  }
  if options.limit > 0 {
    args.push(b"LIMIT")
    args.push(arg_int64(options.offset))
    args.push(arg_int64(options.limit))
  }
  push_some(args, b"FILTER", options.filter.map(arg_string))
  push_some(args, b"TIMEOUT", options.timeout.map(arg_int64))
  match options.cursor_count {
    Some(count) => {
      args.push(b"WITHCURSOR")
      args.push(b"COUNT")
      args.push(arg_int64(count))
      push_some(args, b"MAXIDLE", options.max_idle.map(arg_int64))
    }
    None => ()
  }
  push_query_tail(args, options.params, options.dialect)
  decode_aggregate(self.command(args), options.cursor_count is Some(_))
}

///|
/// `FT.CURSOR READ index cursor [COUNT n]`: the next page of an aggregation.
pub async fn Client::ft_cursor_read(
  self : Client,
  index : String,
  cursor : Int64,
  count? : Int64,
) -> AggregateResult raise RedisError {
  let args : Array[Bytes] = [
    b"FT.CURSOR",
    b"READ",
    arg_string(index),
    arg_int64(cursor),
  ]
  push_some(args, b"COUNT", count.map(arg_int64))
  decode_aggregate(self.command(args), true)
}

///|
/// `FT.CURSOR DEL index cursor`: drop a cursor and the rows it still holds.
pub async fn Client::ft_cursor_del(
  self : Client,
  index : String,
  cursor : Int64,
) -> Unit raise RedisError {
  status_ok(
    self.command([b"FT.CURSOR", b"DEL", arg_string(index), arg_int64(cursor)]),
  )
}

///|
/// An aggregation reply as an `AggregateResult`. Both protocols wrap the rows and the
/// cursor id in a two-element array when the query asked for a cursor.
fn decode_aggregate(
  reply : @resp.RespValue,
  with_cursor : Bool,
) -> AggregateResult raise RedisError {
  match reply {
    @resp.Array(items) => {
      let wrapped = with_cursor &&
        items.length() == 2 &&
        (items[0] is @resp.Array(_) || items[0] is @resp.RespMap(_))
      if wrapped {
        let body = decode_aggregate_body(items[0])
        {
          total: body.total,
          rows: body.rows,
          cursor: Some(expect_int64(items[1])),
        }
      } else {
        decode_aggregate_body(reply)
      }
    }
    other => decode_aggregate_body(other)
  }
}

///|
/// The rows of an aggregation reply, without the cursor wrapper.
fn decode_aggregate_body(
  reply : @resp.RespValue,
) -> AggregateResult raise RedisError {
  match reply {
    @resp.RespMap(_) => {
      let mut total = 0L
      let rows : Array[Array[(String, FieldValue)]] = []
      for (key, value) in expect_map(reply) {
        match expect_text(key) {
          "total_results" => total = expect_int64(value)
          "results" =>
            for item in expect_array(value) {
              rows.push(decode_row_resp3(item))
            }
          _ => ()
        }
      }
      { total, rows, cursor: None, }
    }
    @resp.Array(items) => {
      guard items.length() > 0 else { raise Protocol("empty aggregate reply") }
      {
        total: expect_int64(items[0]),
        rows: decode_rows_resp2(items[1:].to_owned()),
        cursor: None,
      }
    }
    other =>
      raise Protocol(
        "expected an aggregate reply, got " + @resp.resp_kind(other),
      )
  }
}

///|
/// RESP2 rows: each a flat array of field, value, field, value.
fn decode_rows_resp2(
  items : Array[@resp.RespValue],
) -> Array[Array[(String, FieldValue)]] raise RedisError {
  let rows : Array[Array[(String, FieldValue)]] = []
  for item in items {
    let flat = expect_array(item)
    let row : Array[(String, FieldValue)] = []
    let mut at = 0
    while at + 1 < flat.length() {
      row.push((expect_text(flat[at]), field_value(flat[at + 1])))
      at += 2
    }
    rows.push(row)
  }
  rows
}

///|
/// One RESP3 row, whose values live under `extra_attributes`.
fn decode_row_resp3(
  item : @resp.RespValue,
) -> Array[(String, FieldValue)] raise RedisError {
  let row : Array[(String, FieldValue)] = []
  for (key, value) in expect_map(item) {
    if expect_text(key) == "extra_attributes" {
      for (name, field) in expect_map(value) {
        row.push((expect_text(name), field_value(field)))
      }
    }
  }
  row
}

///|
/// `FT.TAGVALS index field`: the distinct values of a tag field.
pub async fn Client::ft_tagvals(
  self : Client,
  index : String,
  field : String,
) -> Array[String] raise RedisError {
  expect_text_list(
    self.command([b"FT.TAGVALS", arg_string(index), arg_string(field)]),
  )
}

///|
/// One term the index does not know, and what it suggests instead.
pub(all) struct SpellCheckTerm {
  term : String
  /// Each suggestion with its distance from the query term.
  suggestions : Array[(Double, String)]
}
