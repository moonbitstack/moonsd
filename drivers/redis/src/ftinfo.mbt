// RediSearch explain, profile, and FT.INFO metadata decoders.

///|
/// `FT.EXPLAIN index query [DIALECT d]`: the query as the engine interprets it.
pub async fn Client::ft_explain(
  self : Client,
  index : String,
  query : String,
  dialect? : Int32,
) -> String raise RedisError {
  let args : Array[Bytes] = [
    b"FT.EXPLAIN",
    arg_string(index),
    arg_string(query),
  ]
  push_some(args, b"DIALECT", dialect.map(arg_int))
  expect_text(self.command(args))
}

///|
/// `FT.EXPLAINCLI index query [DIALECT d]`: the same, one line per node.
pub async fn Client::ft_explaincli(
  self : Client,
  index : String,
  query : String,
  dialect? : Int32,
) -> Array[String] raise RedisError {
  let args : Array[Bytes] = [
    b"FT.EXPLAINCLI",
    arg_string(index),
    arg_string(query),
  ]
  push_some(args, b"DIALECT", dialect.map(arg_int))
  expect_text_list(self.command(args))
}

///|
/// `FT.PROFILE index SEARCH|AGGREGATE [LIMITED] QUERY query`: the ordinary reply and the
/// timing breakdown beside it, as the protocol carries them. The second element is a
/// nested profile whose shape the search engine documents, so it stays as it arrives.
pub async fn Client::ft_profile(
  self : Client,
  index : String,
  aggregate : Bool,
  query : String,
  limited? : Bool,
) -> @resp.RespValue raise RedisError {
  let args : Array[Bytes] = [b"FT.PROFILE", arg_string(index)]
  args.push(if aggregate { b"AGGREGATE" } else { b"SEARCH" })
  if limited.unwrap_or(false) {
    args.push(b"LIMITED")
  }
  args.push(b"QUERY")
  args.push(arg_string(query))
  self.command(args)
}

///|
/// One indexed field as `FT.INFO` describes it.
pub(all) struct IndexField {
  /// The hash field or JSONPath.
  identifier : String
  /// The name queries use.
  attribute : String
  /// `TEXT`, `TAG`, `NUMERIC`, `GEO` or `VECTOR`.
  type_ : String
  sortable : Bool
  unf : Bool
  noindex : Bool
  weight : Double
}

///|
/// What `FT.INFO` reports about an index: its size, its schema and its settings.
pub(all) struct IndexInfo {
  name : String
  /// `HASH` or `JSON`.
  key_type : String
  prefixes : Array[String]
  filter : String?
  default_score : Double
  num_docs : Int64
  max_doc_id : Int64
  num_terms : Int64
  num_records : Int64
  /// Whether a background scan is still running.
  indexing : Bool
  percent_indexed : Double
  indexing_failures : Int64
  attributes : Array[IndexField]
}

///|
/// `FT.INFO index`: the index's size, schema and settings.
pub async fn Client::ft_info(
  self : Client,
  index : String,
) -> IndexInfo raise RedisError {
  let mut name = index
  let mut key_type = "HASH"
  let mut prefixes : Array[String] = []
  let mut filter : String? = None
  let mut default_score = 1.0
  let mut num_docs = 0L
  let mut max_doc_id = 0L
  let mut num_terms = 0L
  let mut num_records = 0L
  let mut indexing = false
  let mut percent_indexed = 0.0
  let mut indexing_failures = 0L
  let attributes : Array[IndexField] = []
  for (key, value) in field_pairs(self.command([b"FT.INFO", arg_string(index)])) {
    match key {
      "index_name" => name = expect_text(value)
      "num_docs" => num_docs = expect_int64(value)
      "max_doc_id" => max_doc_id = expect_int64(value)
      "num_terms" => num_terms = expect_int64(value)
      "num_records" => num_records = expect_int64(value)
      "indexing" => indexing = expect_int64(value) != 0
      "percent_indexed" => percent_indexed = expect_double(value)
      "hash_indexing_failures" => indexing_failures = expect_int64(value)
      "index_definition" =>
        for (definition_key, definition) in field_pairs(value) {
          match definition_key {
            "key_type" => key_type = expect_text(definition)
            "prefixes" => prefixes = expect_text_list(definition)
            "filter" => filter = Some(expect_text(definition))
            "default_score" => default_score = expect_double(definition)
            _ => ()
          }
        }
      "attributes" =>
        for field in expect_array(value) {
          attributes.push(decode_index_field(field))
        }
      _ => ()
    }
  }
  {
    name,
    key_type,
    prefixes,
    filter,
    default_score,
    num_docs,
    max_doc_id,
    num_terms,
    num_records,
    indexing,
    percent_indexed,
    indexing_failures,
    attributes,
  }
}

///|
/// One entry of `FT.INFO`'s `attributes`. RESP2 writes a flat list whose flags stand alone
/// (`SORTABLE`, then `UNF`); RESP3 writes a map with a `flags` array.
fn decode_index_field(reply : @resp.RespValue) -> IndexField raise RedisError {
  let mut identifier = ""
  let mut attribute = ""
  let mut type_ = ""
  let mut sortable = false
  let mut unf = false
  let mut noindex = false
  let mut weight = 1.0
  match reply {
    @resp.RespMap(pairs) =>
      for (key, value) in pairs {
        match expect_text(key) {
          "identifier" => identifier = expect_text(value)
          "attribute" => attribute = expect_text(value)
          "type" => type_ = expect_text(value)
          "WEIGHT" => weight = expect_double(value)
          "flags" =>
            for flag in expect_array(value) {
              match expect_text(flag) {
                "SORTABLE" => sortable = true
                "UNF" => unf = true
                "NOINDEX" => noindex = true
                _ => ()
              }
            }
          _ => ()
        }
      }
    other => {
      let items = expect_array(other)
      let mut at = 0
      while at < items.length() {
        let key = expect_text(items[at])
        match key {
          "SORTABLE" => {
            sortable = true
            at += 1
            if at < items.length() && expect_text(items[at]) == "UNF" {
              unf = true
              at += 1
            }
          }
          "UNF" => {
            unf = true
            at += 1
          }
          "NOINDEX" => {
            noindex = true
            at += 1
          }
          "NOSTEM"
          | "CASESENSITIVE"
          | "WITHSUFFIXTRIE"
          | "INDEXEMPTY"
          | "INDEXMISSING" => at += 1
          _ => {
            let value = if at + 1 < items.length() {
              items[at + 1]
            } else {
              @resp.Null
            }
            match key {
              "identifier" => identifier = expect_text(value)
              "attribute" => attribute = expect_text(value)
              "type" => type_ = expect_text(value)
              "WEIGHT" => weight = expect_double(value)
              _ => ()
            }
            at += 2
          }
        }
      }
    }
  }
  { identifier, attribute, type_, sortable, unf, noindex, weight, }
}

///|
/// How a hybrid query fuses the two branches.
#derive(Eq, Debug)
pub(all) enum Fusion {
  /// Reciprocal rank fusion, the default.
  Rrf
  /// A weighted sum of the two scores.
  Linear
}

///|
pub extend Fusion with Debug::{to_repr}

///|
pub extend Fusion with Eq::{not_equal, equal}

///|
/// The options `FT.HYBRID` takes besides the index, the text query and the vector.
pub(all) struct HybridOptions {
  /// How many nearest neighbours the vector branch considers.
  knn : Int64
  /// How hard the HNSW graph is searched; `None` leaves the server default.
  ef_runtime : Int64?
  /// Keep neighbours within this radius instead of the `knn` nearest, with this epsilon.
  radius : (Double, Double)?
  /// The fusion method; `None` leaves the server's `RRF`.
  fusion : Fusion?
  /// `RRF`'s (window, constant), or `LINEAR`'s (alpha, beta).
  fusion_params : (Double, Double)?
  /// The fields to return; `["*"]` returns the whole document.
  load : Array[String]
  sort_by : SortKey?
  offset : Int64
  /// 0 leaves the server's default of 10.
  limit : Int64
  /// A post-fusion filter expression.
  filter : String?
  /// Extra `PARAMS` values; the vector itself is added by `ft_hybrid`.
  params : Array[(String, Bytes)]
  timeout : Int64?
}

///|
/// `FT.HYBRID`'s options at their documented defaults.
pub let hybrid_default : HybridOptions = HybridOptions::{
  knn: 10,
  ef_runtime: None,
  radius: None,
  fusion: None,
  fusion_params: None,
  load: [],
  sort_by: None,
  offset: 0,
  limit: 0,
  filter: None,
  params: [],
  timeout: None,
}
