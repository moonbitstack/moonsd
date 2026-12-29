// RediSearch spellcheck, dictionaries, synonyms, autocomplete, and config.

///|
/// `FT.SPELLCHECK index query [DISTANCE d] [DIALECT d]`: the query terms the index knows
/// nothing about, and what it suggests instead.
pub async fn Client::ft_spellcheck(
  self : Client,
  index : String,
  query : String,
  distance? : Int32,
  dialect? : Int32,
) -> Array[SpellCheckTerm] raise RedisError {
  let args : Array[Bytes] = [
    b"FT.SPELLCHECK",
    arg_string(index),
    arg_string(query),
  ]
  push_some(args, b"DISTANCE", distance.map(arg_int))
  push_some(args, b"DIALECT", dialect.map(arg_int))
  // RESP3 keys the terms by name under `results`; RESP2 writes `[TERM, term, [...]]`.
  let terms : Array[(String, @resp.RespValue)] = []
  match self.command(args) {
    @resp.RespMap(map) =>
      for (key, value) in map {
        if expect_text(key) == "results" {
          for (name, suggestions) in expect_map(value) {
            terms.push((expect_text(name), suggestions))
          }
        }
      }
    other =>
      for entry in expect_array(other) {
        let fields = expect_array(entry)
        guard fields.length() >= 3 else {
          raise Protocol("unexpected FT.SPELLCHECK entry")
        }
        terms.push((expect_text(fields[1]), fields[2]))
      }
  }
  let out : Array[SpellCheckTerm] = []
  for (term, suggestions) in terms {
    let found : Array[(Double, String)] = []
    for item in expect_array(suggestions) {
      match item {
        @resp.Array(pair) => {
          guard pair.length() >= 2 else {
            raise Protocol("unexpected FT.SPELLCHECK suggestion")
          }
          found.push((expect_double(pair[0]), expect_text(pair[1])))
        }
        // RESP3 writes one `{suggestion: distance}` map per suggestion.
        @resp.RespMap(one) =>
          for (suggestion, distance) in one {
            found.push((expect_double(distance), expect_text(suggestion)))
          }
        _ => raise Protocol("unexpected FT.SPELLCHECK suggestion")
      }
    }
    out.push({ term, suggestions: found, })
  }
  out
}

///|
/// `FT.DICTADD dictionary term [term ...]`: add terms to a spelling dictionary, returning
/// how many were new.
pub async fn Client::ft_dictadd(
  self : Client,
  dictionary : String,
  terms : Array[String],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"FT.DICTADD", arg_string(dictionary)]
  for term in terms {
    args.push(arg_string(term))
  }
  expect_int64(self.command(args))
}

///|
/// `FT.DICTDEL dictionary term [term ...]`: remove terms, returning how many existed.
pub async fn Client::ft_dictdel(
  self : Client,
  dictionary : String,
  terms : Array[String],
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [b"FT.DICTDEL", arg_string(dictionary)]
  for term in terms {
    args.push(arg_string(term))
  }
  expect_int64(self.command(args))
}

///|
/// `FT.DICTDUMP dictionary`: every term in a dictionary.
pub async fn Client::ft_dictdump(
  self : Client,
  dictionary : String,
) -> Array[String] raise RedisError {
  expect_text_list(self.command([b"FT.DICTDUMP", arg_string(dictionary)]))
}

///|
/// `FT.SYNUPDATE index group [SKIPINITIALSCAN] term [term ...]`: put the terms in one
/// synonym group.
pub async fn Client::ft_synupdate(
  self : Client,
  index : String,
  group : String,
  terms : Array[String],
  skip_initial_scan? : Bool,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [
    b"FT.SYNUPDATE",
    arg_string(index),
    arg_string(group),
  ]
  if skip_initial_scan.unwrap_or(false) {
    args.push(b"SKIPINITIALSCAN")
  }
  for term in terms {
    args.push(arg_string(term))
  }
  status_ok(self.command(args))
}

///|
/// `FT.SYNDUMP index`: each term that has synonyms, and the groups it belongs to.
pub async fn Client::ft_syndump(
  self : Client,
  index : String,
) -> Array[(String, Array[String])] raise RedisError {
  let out : Array[(String, Array[String])] = []
  match self.command([b"FT.SYNDUMP", arg_string(index)]) {
    @resp.RespMap(pairs) =>
      for (term, groups) in pairs {
        out.push((expect_text(term), expect_text_list(groups)))
      }
    other => {
      let flat = expect_array(other)
      guard flat.length() % 2 == 0 else {
        raise Protocol("unexpected FT.SYNDUMP reply")
      }
      for at in 0..<(flat.length() / 2) {
        out.push(
          (expect_text(flat[at * 2]), expect_text_list(flat[at * 2 + 1])),
        )
      }
    }
  }
  out
}

///|
/// `FT.SUGADD key suggestion score [INCR] [PAYLOAD payload]`: add a completion, returning
/// how many suggestions the key holds.
pub async fn Client::ft_sugadd(
  self : Client,
  key : String,
  suggestion : String,
  score : Double,
  increment? : Bool,
  payload? : String,
) -> Int64 raise RedisError {
  let args : Array[Bytes] = [
    b"FT.SUGADD",
    arg_string(key),
    arg_string(suggestion),
    arg_double(score),
  ]
  if increment.unwrap_or(false) {
    args.push(b"INCR")
  }
  push_some(args, b"PAYLOAD", payload.map(arg_string))
  expect_int64(self.command(args))
}

///|
/// `FT.SUGGET key prefix [FUZZY] [MAX n]`: the completions starting with `prefix`.
pub async fn Client::ft_sugget(
  self : Client,
  key : String,
  prefix : String,
  fuzzy? : Bool,
  max? : Int64,
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [b"FT.SUGGET", arg_string(key), arg_string(prefix)]
  if fuzzy.unwrap_or(false) {
    args.push(b"FUZZY")
  }
  push_some(args, b"MAX", max.map(arg_int64))
  expect_text_list(self.command(args))
}

///|
/// `FT.SUGGET key prefix WITHSCORES`: the completions and their scores.
pub async fn Client::ft_sugget_scored(
  self : Client,
  key : String,
  prefix : String,
  fuzzy? : Bool,
  max? : Int64,
) -> Array[(String, Double)] raise RedisError {
  let args : Array[Bytes] = [
    b"FT.SUGGET",
    arg_string(key),
    arg_string(prefix),
    b"WITHSCORES",
  ]
  if fuzzy.unwrap_or(false) {
    args.push(b"FUZZY")
  }
  push_some(args, b"MAX", max.map(arg_int64))
  let flat = expect_array(self.command(args))
  let out : Array[(String, Double)] = []
  let mut at = 0
  while at + 1 < flat.length() {
    out.push((expect_text(flat[at]), expect_double(flat[at + 1])))
    at += 2
  }
  out
}

///|
/// `FT.SUGLEN key`: how many completions a key holds.
pub async fn Client::ft_suglen(
  self : Client,
  key : String,
) -> Int64 raise RedisError {
  expect_int64(self.command([b"FT.SUGLEN", arg_string(key)]))
}

///|
/// `FT.SUGDEL key suggestion`: remove a completion. True if it was there.
pub async fn Client::ft_sugdel(
  self : Client,
  key : String,
  suggestion : String,
) -> Bool raise RedisError {
  expect_bool(
    self.command([b"FT.SUGDEL", arg_string(key), arg_string(suggestion)]),
  )
}

///|
/// `FT.CONFIG GET pattern`: the settings whose names match.
pub async fn Client::ft_config_get(
  self : Client,
  pattern : String,
) -> Array[(String, String)] raise RedisError {
  let out : Array[(String, String)] = []
  match self.command([b"FT.CONFIG", b"GET", arg_string(pattern)]) {
    @resp.RespMap(pairs) =>
      for (name, value) in pairs {
        out.push((expect_text(name), expect_text(value)))
      }
    other =>
      for entry in expect_array(other) {
        let pair = expect_array(entry)
        guard pair.length() >= 2 else {
          raise Protocol("unexpected FT.CONFIG GET entry")
        }
        out.push((expect_text(pair[0]), expect_text(pair[1])))
      }
  }
  out
}

///|
/// `FT.CONFIG SET name value`: change a search setting.
pub async fn Client::ft_config_set(
  self : Client,
  name : String,
  value : String,
) -> Unit raise RedisError {
  status_ok(
    self.command([b"FT.CONFIG", b"SET", arg_string(name), arg_string(value)]),
  )
}
