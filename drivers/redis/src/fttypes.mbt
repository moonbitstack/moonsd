// The search commands. An index names a set of documents — hash keys or JSON documents
// under a prefix — and a schema says which fields are searchable, sortable, or a vector.
// `FT.SEARCH` answers with documents, `FT.AGGREGATE` with computed rows, and `FT.HYBRID`
// fuses a text search and a vector search into one ranking.
// https://redis.io/docs/latest/commands/?group=search

///|
/// One value in a search or aggregate reply: the fields of a document as text, and the
/// computed values of an aggregation as the type the server sent.
#derive(Eq, Debug)
pub(all) enum FieldValue {
  Text(String)
  Integer(Int64)
  Number(Double)
  Null
}

///|
pub extend FieldValue with Debug::{to_repr}

///|
pub extend FieldValue with Eq::{not_equal, equal}

///|
/// A reply value as a `FieldValue`.
pub fn field_value(reply : @resp.RespValue) -> FieldValue {
  match reply {
    @resp.Integer(n) => Integer(n)
    @resp.Double(d) => Number(d)
    @resp.SimpleString(s) => Text(s)
    @resp.BulkString(b) | @resp.VerbatimString(_, b) =>
      Text(@utf8.decode_lossy(b[:]))
    _ => Null
  }
}

///|
/// A value as text, for the callers that only ever see text.
pub fn FieldValue::text(self : FieldValue) -> String? {
  match self {
    Text(s) => Some(s)
    Integer(n) => Some(n.to_string())
    Number(d) => Some(d.to_string())
    Null => None
  }
}

///|
/// A value as an integer, when it holds one.
pub fn FieldValue::int(self : FieldValue) -> Int64? {
  match self {
    Integer(n) => Some(n)
    Number(d) => Some(d.to_int64())
    Text(s) => {
      let n = @string.parse_int64(s) catch { _ => return None }
      Some(n)
    }
    Null => None
  }
}

///|
/// A value as a double, when it holds one.
pub fn FieldValue::double(self : FieldValue) -> Double? {
  match self {
    Integer(n) => Some(n.to_double())
    Number(d) => Some(d)
    Text(s) => {
      let d = @string.parse_double(s) catch { _ => return None }
      Some(d)
    }
    Null => None
  }
}

///|
/// One document a query returned: its key, the fields asked for, and the score, payload or
/// sort key when the query asked for them.
pub(all) struct SearchHit {
  id : String
  fields : Array[(String, @resp.RespValue)]
  score : Double?
  payload : Bytes?
  sort_key : String?
}

///|
/// The field `name` of a hit as text, or `None` when the query did not return it.
pub fn SearchHit::field(self : SearchHit, name : String) -> String? {
  for (field, value) in self.fields {
    if field == name {
      return field_value(value).text()
    }
  }
  None
}

///|
/// What `FT.SEARCH` and `FT.HYBRID` answer: how many documents matched, the ones this page
/// returned, and any warning the query raised.
pub(all) struct SearchResult {
  /// The total number of matches, before `LIMIT`.
  total : Int64
  hits : Array[SearchHit]
  warnings : Array[String]
}

///|
/// What `FT.AGGREGATE` and `FT.CURSOR READ` answer: the rows, and the cursor id to read
/// more with.
pub(all) struct AggregateResult {
  total : Int64
  /// Each row is the field/value pairs in the order the server produced them.
  rows : Array[Array[(String, FieldValue)]]
  /// The id to read more with `ft_cursor_read`, or `None` when the reply came whole.
  cursor : Int64?
}

///|
/// The value of `name` in an aggregate row.
pub fn aggregate_field(
  row : Array[(String, FieldValue)],
  name : String,
) -> FieldValue? {
  for (field, value) in row {
    if field == name {
      return Some(value)
    }
  }
  None
}

///|
/// A field to sort by and the direction.
pub(all) struct SortKey {
  field : String
  /// True for `ASC`, false for `DESC`.
  ascending : Bool
}

///|
/// Which fragments of each field `SUMMARIZE` returns, and with what separator.
pub(all) struct Summarize {
  fields : Array[String]
  /// The number of fragments per field; the server picks 3 by default.
  fragments : Int64?
  /// The length of each fragment in words.
  length : Int64?
  separator : String?
}

///|
/// A numeric range a document's field must fall in.
pub(all) struct NumericFilter {
  field : String
  /// The lower bound as text, so `-inf`, `+inf` and the exclusive `(1` can be written.
  min : String
  /// The upper bound as text.
  max : String
}

///|
/// A distance a document's geo field must fall within.
pub(all) struct GeoFilter {
  field : String
  longitude : Double
  latitude : Double
  radius : Double
  /// `m`, `km`, `mi` or `ft`.
  unit : String
}

///|
/// The options `FT.SEARCH` takes besides the index and the query.
pub(all) struct SearchOptions {
  /// Return only the ids.
  nocontent : Bool
  /// Do not stem the query terms.
  verbatim : Bool
  with_scores : Bool
  with_payloads : Bool
  with_sort_keys : Bool
  /// The fields to return; empty returns them all.
  return_fields : Array[String]
  /// The fields to wrap matches in `<b>` tags in; empty leaves them alone.
  highlight : Array[String]
  summarize : Summarize?
  sort_by : SortKey?
  /// How many matches to skip; sent only with `limit`.
  offset : Int64
  /// How many matches to return; 0 leaves the server's default of 10.
  limit : Int64
  /// The query dialect, 1 to 4; `None` leaves the server default.
  dialect : Int32?
  /// `PARAMS` values, by the name the query refers to. A vector is raw bytes.
  params : Array[(String, Bytes)]
  timeout : Int64?
  /// Restrict the search to these keys.
  in_keys : Array[String]
  /// Restrict the search to these fields.
  in_fields : Array[String]
  filter : NumericFilter?
  geo_filter : GeoFilter?
  /// `TFIDF`, `BM25STD`, `DISMAX` or a scorer a module registered.
  scorer : String?
  /// How far apart the query terms may be, in words.
  slop : Int64?
  language : String?
  /// Return the score breakdown alongside each hit.
  explain_score : Bool
}

///|
/// `FT.SEARCH`'s options at their documented defaults.
pub let search_default : SearchOptions = SearchOptions::{
  nocontent: false,
  verbatim: false,
  with_scores: false,
  with_payloads: false,
  with_sort_keys: false,
  return_fields: [],
  highlight: [],
  summarize: None,
  sort_by: None,
  offset: 0,
  limit: 0,
  dialect: None,
  params: [],
  timeout: None,
  in_keys: [],
  in_fields: [],
  filter: None,
  geo_filter: None,
  scorer: None,
  slop: None,
  language: None,
  explain_score: false,
}

///|
/// One `REDUCE` of an aggregation: a function, its arguments, and the name its result
/// takes.
pub(all) struct Reducer {
  /// `COUNT`, `COUNT_DISTINCT`, `SUM`, `AVG`, `MIN`, `MAX`, `QUANTILE`, `STDDEV`,
  /// `TOLIST`, `FIRST_VALUE` or `RANDOM_SAMPLE`.
  function : String
  /// The arguments as the query language writes them: `0` for `COUNT`, `@price` for `SUM`,
  /// `2 @price 0.5` for `QUANTILE`.
  args : Array[String]
  as_ : String?
}

///|
/// The options `FT.AGGREGATE` takes besides the index and the query.
pub(all) struct AggregateOptions {
  verbatim : Bool
  /// The fields to carry into the result; `["*"]` loads all of them.
  load : Array[String]
  group_by : Array[String]
  reducers : Array[Reducer]
  /// `APPLY` steps: an expression and the name its result takes.
  apply : Array[(String, String)]
  sort_by : Array[SortKey]
  offset : Int64
  /// 0 leaves the server's default of 10.
  limit : Int64
  /// A post-aggregation filter expression.
  filter : String?
  params : Array[(String, Bytes)]
  dialect : Int32?
  timeout : Int64?
  /// Ask for a cursor holding this many rows per read.
  cursor_count : Int64?
  /// Close an idle cursor after this many milliseconds.
  max_idle : Int64?
}

///|
/// `FT.AGGREGATE`'s options at their documented defaults.
pub let aggregate_default : AggregateOptions = AggregateOptions::{
  verbatim: false,
  load: [],
  group_by: [],
  reducers: [],
  apply: [],
  sort_by: [],
  offset: 0,
  limit: 0,
  filter: None,
  params: [],
  dialect: None,
  timeout: None,
  cursor_count: None,
  max_idle: None,
}

///|
/// What an index is built over.
#derive(Eq, Debug)
pub(all) enum IndexKind {
  Hash
  Json
}

///|
pub extend IndexKind with Debug::{to_repr}

///|
pub extend IndexKind with Eq::{not_equal, equal}

///|
/// The type of one schema field.
#derive(Eq, Debug)
pub(all) enum SchemaKind {
  Text
  Tag
  Numeric
  Geo
  Vector
}

///|
pub extend SchemaKind with Debug::{to_repr}

///|
pub extend SchemaKind with Eq::{not_equal, equal}

///|
/// How a vector field is indexed: `Flat` scans every vector, `Hnsw` builds a navigable
/// small-world graph over them.
#derive(Eq, Debug)
pub(all) enum VectorAlgorithm {
  Flat
  Hnsw
}

///|
pub extend VectorAlgorithm with Debug::{to_repr}

///|
pub extend VectorAlgorithm with Eq::{not_equal, equal}

///|
/// The parameters a `VECTOR` field takes.
pub(all) struct VectorSpec {
  algorithm : VectorAlgorithm
  /// How many dimensions each vector has.
  dim : Int32
  /// `FLOAT32`, `FLOAT64`, `BFLOAT16`, `FLOAT16`, `INT8` or `UINT8`.
  element : String
  /// `L2`, `IP` or `COSINE`.
  distance : String
  initial_cap : Int64?
  block_size : Int64?
  /// `HNSW` only: edges per node.
  m : Int64?
  /// `HNSW` only: the candidate list size during construction.
  ef_construction : Int64?
  /// `HNSW` only: the candidate list size during a query.
  ef_runtime : Int64?
  /// `HNSW` only: the range query precision.
  epsilon : Double?
}
