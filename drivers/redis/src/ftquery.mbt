// RediSearch index lifecycle, aliases, and FT.SEARCH commands.

///|
/// `FT.CREATE index [ON HASH|JSON] [PREFIX n ...] [FILTER expr] [LANGUAGE l]
/// [LANGUAGE_FIELD f] [SCORE s] [SCORE_FIELD f] [TEMPORARY secs] [STOPWORDS n ...]
/// SCHEMA field...`: build an index over the documents `schema` describes.
pub async fn Client::ft_create(
  self : Client,
  index : String,
  schema : Schema,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"FT.CREATE", arg_string(index)]
  args.push(b"ON")
  args.push(
    match schema.on {
      Hash => b"HASH"
      Json => b"JSON"
    },
  )
  if schema.prefixes.length() > 0 {
    args.push(b"PREFIX")
    args.push(arg_int(schema.prefixes.length()))
    for prefix in schema.prefixes {
      args.push(arg_string(prefix))
    }
  }
  push_some(args, b"FILTER", schema.filter.map(arg_string))
  push_some(args, b"LANGUAGE", schema.language.map(arg_string))
  push_some(args, b"LANGUAGE_FIELD", schema.language_field.map(arg_string))
  push_some(args, b"SCORE", schema.score.map(arg_double))
  push_some(args, b"SCORE_FIELD", schema.score_field.map(arg_string))
  push_some(args, b"TEMPORARY", schema.temporary.map(arg_int64))
  match schema.stopwords {
    Some(words) => {
      args.push(b"STOPWORDS")
      args.push(arg_int(words.length()))
      for word in words {
        args.push(arg_string(word))
      }
    }
    None => ()
  }
  args.push(b"SCHEMA")
  for field in schema.fields {
    encode_schema_field(args, field)
  }
  status_ok(self.command(args))
}

///|
/// `FT.ALTER index [SKIPINITIALSCAN] SCHEMA ADD field...`: add fields to a live index.
/// `skip_initial_scan` leaves the documents already indexed unbackfilled.
pub async fn Client::ft_alter(
  self : Client,
  index : String,
  fields : Array[SchemaField],
  skip_initial_scan? : Bool,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"FT.ALTER", arg_string(index)]
  if skip_initial_scan.unwrap_or(false) {
    args.push(b"SKIPINITIALSCAN")
  }
  args.push(b"SCHEMA")
  args.push(b"ADD")
  for field in fields {
    encode_schema_field(args, field)
  }
  status_ok(self.command(args))
}

///|
/// `FT.DROPINDEX index [DD]`: drop an index, and with `delete_documents` the documents it
/// indexed.
pub async fn Client::ft_dropindex(
  self : Client,
  index : String,
  delete_documents? : Bool,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"FT.DROPINDEX", arg_string(index)]
  if delete_documents.unwrap_or(false) {
    args.push(b"DD")
  }
  status_ok(self.command(args))
}

///|
/// `FT._LIST`: the names of the indexes.
pub async fn Client::ft_list(self : Client) -> Array[String] raise RedisError {
  expect_text_list(self.command([b"FT._LIST"]))
}

///|
/// `FT.ALIASADD alias index`: make `alias` another name for `index`.
pub async fn Client::ft_aliasadd(
  self : Client,
  alias_name : String,
  index : String,
) -> Unit raise RedisError {
  status_ok(
    self.command([b"FT.ALIASADD", arg_string(alias_name), arg_string(index)]),
  )
}

///|
/// `FT.ALIASUPDATE alias index`: point an existing alias at another index.
pub async fn Client::ft_aliasupdate(
  self : Client,
  alias_name : String,
  index : String,
) -> Unit raise RedisError {
  status_ok(
    self.command([b"FT.ALIASUPDATE", arg_string(alias_name), arg_string(index)]),
  )
}

///|
/// `FT.ALIASDEL alias`: drop an alias.
pub async fn Client::ft_aliasdel(
  self : Client,
  alias_name : String,
) -> Unit raise RedisError {
  status_ok(self.command([b"FT.ALIASDEL", arg_string(alias_name)]))
}

///|
/// Append `PARAMS` and `DIALECT`, which the query commands take last.
fn push_query_tail(
  args : Array[Bytes],
  params : Array[(String, Bytes)],
  dialect : Int32?,
) -> Unit {
  if params.length() > 0 {
    args.push(b"PARAMS")
    args.push(arg_int(params.length() * 2))
    for (name, value) in params {
      args.push(arg_string(name))
      args.push(value)
    }
  }
  push_some(args, b"DIALECT", dialect.map(arg_int))
}

///|
/// `FT.SEARCH index query [options]`: the documents that match `query`, with the scoring,
/// paging, sorting and projection `options` asks for.
pub async fn Client::ft_search(
  self : Client,
  index : String,
  query : String,
  options? : SearchOptions,
) -> SearchResult raise RedisError {
  let options = options.unwrap_or(search_default)
  let args : Array[Bytes] = [b"FT.SEARCH", arg_string(index), arg_string(query)]
  if options.nocontent {
    args.push(b"NOCONTENT")
  }
  if options.verbatim {
    args.push(b"VERBATIM")
  }
  if options.with_scores {
    args.push(b"WITHSCORES")
  }
  if options.with_payloads {
    args.push(b"WITHPAYLOADS")
  }
  if options.with_sort_keys {
    args.push(b"WITHSORTKEYS")
  }
  if options.return_fields.length() > 0 {
    args.push(b"RETURN")
    args.push(arg_int(options.return_fields.length()))
    for field in options.return_fields {
      args.push(arg_string(field))
    }
  }
  match options.summarize {
    Some(summarize) => {
      args.push(b"SUMMARIZE")
      if summarize.fields.length() > 0 {
        args.push(arg_int(summarize.fields.length()))
        for field in summarize.fields {
          args.push(arg_string(field))
        }
      }
      push_some(args, b"FRAGS", summarize.fragments.map(arg_int64))
      push_some(args, b"LEN", summarize.length.map(arg_int64))
      push_some(args, b"SEPARATOR", summarize.separator.map(arg_string))
    }
    None => ()
  }
  if options.highlight.length() > 0 {
    args.push(b"HIGHLIGHT")
    args.push(arg_int(options.highlight.length()))
    for field in options.highlight {
      args.push(arg_string(field))
    }
  }
  push_some(args, b"SLOP", options.slop.map(arg_int64))
  push_some(args, b"TIMEOUT", options.timeout.map(arg_int64))
  if options.in_keys.length() > 0 {
    args.push(b"INKEYS")
    args.push(arg_int(options.in_keys.length()))
    for key in options.in_keys {
      args.push(arg_string(key))
    }
  }
  if options.in_fields.length() > 0 {
    args.push(b"INFIELDS")
    args.push(arg_int(options.in_fields.length()))
    for field in options.in_fields {
      args.push(arg_string(field))
    }
  }
  match options.sort_by {
    Some(sort) => {
      args.push(b"SORTBY")
      args.push(arg_string(sort.field))
      args.push(if sort.ascending { b"ASC" } else { b"DESC" })
    }
    None => ()
  }
  match options.filter {
    Some(filter) => {
      args.push(b"FILTER")
      args.push(arg_string(filter.field))
      args.push(arg_string(filter.min))
      args.push(arg_string(filter.max))
    }
    None => ()
  }
  match options.geo_filter {
    Some(filter) => {
      args.push(b"GEOFILTER")
      args.push(arg_string(filter.field))
      args.push(arg_double(filter.longitude))
      args.push(arg_double(filter.latitude))
      args.push(arg_double(filter.radius))
      args.push(arg_string(filter.unit))
    }
    None => ()
  }
  if options.limit > 0 {
    args.push(b"LIMIT")
    args.push(arg_int64(options.offset))
    args.push(arg_int64(options.limit))
  }
  push_some(args, b"SCORER", options.scorer.map(arg_string))
  push_some(args, b"LANGUAGE", options.language.map(arg_string))
  if options.explain_score {
    args.push(b"EXPLAINSCORE")
  }
  push_query_tail(args, options.params, options.dialect)
  decode_search(self.command(args), options)
}

///|
/// The extras a search reply carries between the id and the fields, in the order the
/// server writes them.
priv struct HitShape {
  with_scores : Bool
  with_payloads : Bool
  with_sort_keys : Bool
  nocontent : Bool
}

///|
/// A search reply as a `SearchResult`, from either protocol.
fn decode_search(
  reply : @resp.RespValue,
  options : SearchOptions,
) -> SearchResult raise RedisError {
  let shape : HitShape = {
    with_scores: options.with_scores,
    with_payloads: options.with_payloads,
    with_sort_keys: options.with_sort_keys,
    nocontent: options.nocontent,
  }
  match reply {
    @resp.RespMap(_) => decode_search_resp3(reply)
    @resp.Array(items) => decode_search_resp2(items, shape)
    other =>
      raise Protocol("expected a search reply, got " + @resp.resp_kind(other))
  }
}

///|
/// RESP2: `[total, id, score?, payload?, sortkey?, [field, value...], ...]`.
fn decode_search_resp2(
  items : Array[@resp.RespValue],
  shape : HitShape,
) -> SearchResult raise RedisError {
  guard items.length() > 0 else { raise Protocol("empty search reply") }
  let total = expect_int64(items[0])
  let hits : Array[SearchHit] = []
  let mut at = 1
  while at < items.length() {
    let id = expect_text(items[at])
    at += 1
    let score = if shape.with_scores {
      let value = expect_double(items[at])
      at += 1
      Some(value)
    } else {
      None
    }
    let payload = if shape.with_payloads {
      let value = expect_bytes(items[at])
      at += 1
      value
    } else {
      None
    }
    let sort_key = if shape.with_sort_keys {
      let value = expect_text(items[at])
      at += 1
      Some(value)
    } else {
      None
    }
    let fields : Array[(String, @resp.RespValue)] = []
    if !shape.nocontent && at < items.length() {
      let flat = expect_array(items[at])
      at += 1
      let mut index = 0
      while index + 1 < flat.length() {
        fields.push((expect_text(flat[index]), flat[index + 1]))
        index += 2
      }
    }
    hits.push({ id, fields, score, payload, sort_key, })
  }
  { total, hits, warnings: [], }
}

///|
/// RESP3: a map with `total_results`, `results` (each a map of `id`, `score`, `payload`,
/// `sortkey` and `extra_attributes`) and `warning`.
fn decode_search_resp3(
  reply : @resp.RespValue,
) -> SearchResult raise RedisError {
  let mut total = 0L
  let hits : Array[SearchHit] = []
  let warnings : Array[String] = []
  for (key, value) in expect_map(reply) {
    match expect_text(key) {
      "total_results" => total = expect_int64(value)
      "warning" =>
        for item in expect_array(value) {
          warnings.push(expect_text(item))
        }
      "results" =>
        for item in expect_array(value) {
          hits.push(decode_hit_resp3(item))
        }
      _ => ()
    }
  }
  { total, hits, warnings, }
}

///|
/// One RESP3 result entry as a `SearchHit`.
fn decode_hit_resp3(reply : @resp.RespValue) -> SearchHit raise RedisError {
  let mut id = ""
  let mut score : Double? = None
  let mut payload : Bytes? = None
  let mut sort_key : String? = None
  let fields : Array[(String, @resp.RespValue)] = []
  for (key, value) in expect_map(reply) {
    match expect_text(key) {
      "id" => id = expect_text(value)
      "score" => score = Some(expect_double(value))
      "payload" => payload = expect_bytes(value)
      "sortkey" => sort_key = Some(expect_text(value))
      "extra_attributes" =>
        for (name, field) in expect_map(value) {
          fields.push((expect_text(name), field))
        }
      _ => ()
    }
  }
  { id, fields, score, payload, sort_key, }
}
