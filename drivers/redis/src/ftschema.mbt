// RediSearch schema builders, vector specifications, and field encoders.

///|
/// A flat (brute force) vector index over `dim` dimensions.
pub fn VectorSpec::flat(
  dim : Int32,
  element? : String,
  distance? : String,
  initial_cap? : Int64,
  block_size? : Int64,
) -> VectorSpec {
  {
    algorithm: Flat,
    dim,
    element: element.unwrap_or("FLOAT32"),
    distance: distance.unwrap_or("L2"),
    initial_cap,
    block_size,
    m: None,
    ef_construction: None,
    ef_runtime: None,
    epsilon: None,
  }
}

///|
/// An HNSW vector index over `dim` dimensions.
pub fn VectorSpec::hnsw(
  dim : Int32,
  element? : String,
  distance? : String,
  initial_cap? : Int64,
  m? : Int64,
  ef_construction? : Int64,
  ef_runtime? : Int64,
  epsilon? : Double,
) -> VectorSpec {
  {
    algorithm: Hnsw,
    dim,
    element: element.unwrap_or("FLOAT32"),
    distance: distance.unwrap_or("L2"),
    initial_cap,
    block_size: None,
    m,
    ef_construction,
    ef_runtime,
    epsilon,
  }
}

///|
/// One field of a schema: the document field it reads, the name queries use, and the
/// options its type takes.
pub(all) struct SchemaField {
  /// The hash field, or the JSONPath for a JSON index.
  name : String
  kind : SchemaKind
  /// The name the field takes in queries, when it differs from `name`.
  as_ : String?
  sortable : Bool
  /// Sort by the raw value rather than a normalized one.
  unf : Bool
  noindex : Bool
  /// `TEXT` only: the term weight.
  weight : Double?
  /// `TAG` only: the separator between tags, `,` by default.
  separator : String?
  /// `TAG` only: match tags case-sensitively.
  case_sensitive : Bool
  /// `TEXT` only: the phonetic matcher, `dm:en` or `dm:fr`.
  phonetic : String?
  /// `TEXT` only: index the term without stemming it.
  no_stem : Bool
  with_suffix_trie : Bool
  index_empty : Bool
  index_missing : Bool
  /// `VECTOR` only: the algorithm and its parameters.
  vector : VectorSpec?
}

///|
/// A field of the given kind with every option off.
fn schema_field(name : String, kind : SchemaKind, as_ : String?) -> SchemaField {
  {
    name,
    kind,
    as_,
    sortable: false,
    unf: false,
    noindex: false,
    weight: None,
    separator: None,
    case_sensitive: false,
    phonetic: None,
    no_stem: false,
    with_suffix_trie: false,
    index_empty: false,
    index_missing: false,
    vector: None,
  }
}

///|
/// A `TEXT` field.
pub fn SchemaField::text(
  name : String,
  as_? : String,
  sortable? : Bool,
  unf? : Bool,
  noindex? : Bool,
  weight? : Double,
  phonetic? : String,
  no_stem? : Bool,
  with_suffix_trie? : Bool,
  index_empty? : Bool,
  index_missing? : Bool,
) -> SchemaField {
  {
    ..schema_field(name, Text, as_),
    sortable: sortable.unwrap_or(false),
    unf: unf.unwrap_or(false),
    noindex: noindex.unwrap_or(false),
    weight,
    phonetic,
    no_stem: no_stem.unwrap_or(false),
    with_suffix_trie: with_suffix_trie.unwrap_or(false),
    index_empty: index_empty.unwrap_or(false),
    index_missing: index_missing.unwrap_or(false),
  }
}

///|
/// A `TAG` field.
pub fn SchemaField::tag(
  name : String,
  as_? : String,
  separator? : String,
  case_sensitive? : Bool,
  sortable? : Bool,
  unf? : Bool,
  noindex? : Bool,
  with_suffix_trie? : Bool,
  index_empty? : Bool,
  index_missing? : Bool,
) -> SchemaField {
  {
    ..schema_field(name, Tag, as_),
    separator,
    case_sensitive: case_sensitive.unwrap_or(false),
    sortable: sortable.unwrap_or(false),
    unf: unf.unwrap_or(false),
    noindex: noindex.unwrap_or(false),
    with_suffix_trie: with_suffix_trie.unwrap_or(false),
    index_empty: index_empty.unwrap_or(false),
    index_missing: index_missing.unwrap_or(false),
  }
}

///|
/// A `NUMERIC` field.
pub fn SchemaField::numeric(
  name : String,
  as_? : String,
  sortable? : Bool,
  unf? : Bool,
  noindex? : Bool,
  index_empty? : Bool,
  index_missing? : Bool,
) -> SchemaField {
  {
    ..schema_field(name, Numeric, as_),
    sortable: sortable.unwrap_or(false),
    unf: unf.unwrap_or(false),
    noindex: noindex.unwrap_or(false),
    index_empty: index_empty.unwrap_or(false),
    index_missing: index_missing.unwrap_or(false),
  }
}

///|
/// A `GEO` field.
pub fn SchemaField::geo(
  name : String,
  as_? : String,
  sortable? : Bool,
  unf? : Bool,
  noindex? : Bool,
  index_empty? : Bool,
  index_missing? : Bool,
) -> SchemaField {
  {
    ..schema_field(name, Geo, as_),
    sortable: sortable.unwrap_or(false),
    unf: unf.unwrap_or(false),
    noindex: noindex.unwrap_or(false),
    index_empty: index_empty.unwrap_or(false),
    index_missing: index_missing.unwrap_or(false),
  }
}

///|
/// A `VECTOR` field.
pub fn SchemaField::vector(
  name : String,
  spec : VectorSpec,
  as_? : String,
  sortable? : Bool,
  noindex? : Bool,
) -> SchemaField {
  {
    ..schema_field(name, Vector, as_),
    sortable: sortable.unwrap_or(false),
    noindex: noindex.unwrap_or(false),
    vector: Some(spec),
  }
}

///|
/// What `FT.CREATE` builds: the documents it reads and the fields it indexes.
pub(all) struct Schema {
  /// Hash keys or JSON documents.
  on : IndexKind
  /// The key prefixes the index reads; empty indexes every key.
  prefixes : Array[String]
  /// A filter expression a document must match to be indexed.
  filter : String?
  language : String?
  language_field : String?
  score : Double?
  score_field : String?
  /// Build a temporary index that expires after this many seconds.
  temporary : Int64?
  /// The stop words; `None` leaves the server's list, an empty array disables them.
  stopwords : Array[String]?
  fields : Array[SchemaField]
}

///|
/// A schema over `fields` with the default index options.
pub fn Schema::new(fields : Array[SchemaField]) -> Schema {
  {
    on: Hash,
    prefixes: [],
    filter: None,
    language: None,
    language_field: None,
    score: None,
    score_field: None,
    temporary: None,
    stopwords: None,
    fields,
  }
}

///|
/// Append the keywords that describe one field.
fn encode_schema_field(args : Array[Bytes], field : SchemaField) -> Unit {
  args.push(arg_string(field.name))
  push_some(args, b"AS", field.as_.map(arg_string))
  match field.kind {
    Text => {
      args.push(b"TEXT")
      push_some(args, b"WEIGHT", field.weight.map(arg_double))
      if field.no_stem {
        args.push(b"NOSTEM")
      }
      push_some(args, b"PHONETIC", field.phonetic.map(arg_string))
    }
    Tag => {
      args.push(b"TAG")
      push_some(args, b"SEPARATOR", field.separator.map(arg_string))
      if field.case_sensitive {
        args.push(b"CASESENSITIVE")
      }
    }
    Numeric => args.push(b"NUMERIC")
    Geo => args.push(b"GEO")
    Vector => {
      args.push(b"VECTOR")
      match field.vector {
        Some(spec) => encode_vector_spec(args, spec)
        None => ()
      }
    }
  }
  if field.with_suffix_trie {
    args.push(b"WITHSUFFIXTRIE")
  }
  if field.index_empty {
    args.push(b"INDEXEMPTY")
  }
  if field.index_missing {
    args.push(b"INDEXMISSING")
  }
  if field.sortable {
    args.push(b"SORTABLE")
    if field.unf {
      args.push(b"UNF")
    }
  }
  if field.noindex {
    args.push(b"NOINDEX")
  }
}

///|
/// Append `FLAT|HNSW <count> TYPE ... DIM ... DISTANCE_METRIC ...`, the count being the
/// number of tokens that follow the algorithm.
fn encode_vector_spec(args : Array[Bytes], spec : VectorSpec) -> Unit {
  let pairs : Array[Bytes] = [
    b"TYPE",
    arg_string(spec.element),
    b"DIM",
    arg_int(spec.dim),
    b"DISTANCE_METRIC",
    arg_string(spec.distance),
  ]
  match spec.initial_cap {
    Some(n) => {
      pairs.push(b"INITIAL_CAP")
      pairs.push(arg_int64(n))
    }
    None => ()
  }
  match spec.algorithm {
    Flat => {
      match spec.block_size {
        Some(n) => {
          pairs.push(b"BLOCK_SIZE")
          pairs.push(arg_int64(n))
        }
        None => ()
      }
      args.push(b"FLAT")
      args.push(arg_int(pairs.length()))
      for pair in pairs {
        args.push(pair)
      }
    }
    Hnsw => {
      match spec.m {
        Some(n) => {
          pairs.push(b"M")
          pairs.push(arg_int64(n))
        }
        None => ()
      }
      match spec.ef_construction {
        Some(n) => {
          pairs.push(b"EF_CONSTRUCTION")
          pairs.push(arg_int64(n))
        }
        None => ()
      }
      match spec.ef_runtime {
        Some(n) => {
          pairs.push(b"EF_RUNTIME")
          pairs.push(arg_int64(n))
        }
        None => ()
      }
      match spec.epsilon {
        Some(d) => {
          pairs.push(b"EPSILON")
          pairs.push(arg_double(d))
        }
        None => ()
      }
      args.push(b"HNSW")
      args.push(arg_int(pairs.length()))
      for pair in pairs {
        args.push(pair)
      }
    }
  }
}
