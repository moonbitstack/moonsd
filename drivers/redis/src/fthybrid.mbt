// RediSearch FT.HYBRID text and vector fusion search.

///|
/// `FT.HYBRID index SEARCH query VSIM @field $vector [KNN ...] [COMBINE ...] [LOAD ...]
/// [SORTBY ...] [LIMIT ...] [FILTER ...] PARAMS ...`: rank documents by a text search and a
/// vector search at once. `vector` is the query vector as the field's element type writes
/// it, and `vector_field` the name of the schema field it is compared against.
pub async fn Client::ft_hybrid(
  self : Client,
  index : String,
  query : String,
  vector_field : String,
  vector : Bytes,
  options? : HybridOptions,
) -> SearchResult raise RedisError {
  let options = options.unwrap_or(hybrid_default)
  let args : Array[Bytes] = [b"FT.HYBRID", arg_string(index)]
  args.push(b"SEARCH")
  args.push(arg_string(query))
  args.push(b"VSIM")
  args.push(arg_string("@" + vector_field))
  args.push(b"$moonredis_vector")
  match options.radius {
    Some((radius, epsilon)) => {
      args.push(b"RANGE")
      args.push(b"4")
      args.push(b"RADIUS")
      args.push(arg_double(radius))
      args.push(b"EPSILON")
      args.push(arg_double(epsilon))
    }
    None => {
      let knn : Array[Bytes] = [b"K", arg_int64(options.knn)]
      match options.ef_runtime {
        Some(n) => {
          knn.push(b"EF_RUNTIME")
          knn.push(arg_int64(n))
        }
        None => ()
      }
      args.push(b"KNN")
      args.push(arg_int(knn.length()))
      for item in knn {
        args.push(item)
      }
    }
  }
  match options.fusion {
    Some(fusion) => {
      args.push(b"COMBINE")
      args.push(
        match fusion {
          Rrf => b"RRF"
          Linear => b"LINEAR"
        },
      )
      let params : Array[Bytes] = []
      match (fusion, options.fusion_params) {
        (Rrf, Some((window, constant))) => {
          params.push(b"WINDOW")
          params.push(arg_double(window))
          params.push(b"CONSTANT")
          params.push(arg_double(constant))
        }
        (Linear, Some((alpha, beta))) => {
          params.push(b"ALPHA")
          params.push(arg_double(alpha))
          params.push(b"BETA")
          params.push(arg_double(beta))
        }
        _ => ()
      }
      args.push(arg_int(params.length()))
      for item in params {
        args.push(item)
      }
    }
    None => ()
  }
  if options.load.length() > 0 {
    args.push(b"LOAD")
    args.push(arg_int(options.load.length()))
    for field in options.load {
      args.push(arg_string(field))
    }
  }
  push_some(args, b"FILTER", options.filter.map(arg_string))
  if options.limit > 0 {
    args.push(b"LIMIT")
    args.push(arg_int64(options.offset))
    args.push(arg_int64(options.limit))
  }
  match options.sort_by {
    Some(sort) => {
      args.push(b"SORTBY")
      args.push(b"2")
      args.push(arg_string(sort.field))
      args.push(if sort.ascending { b"ASC" } else { b"DESC" })
    }
    None => ()
  }
  push_some(args, b"TIMEOUT", options.timeout.map(arg_int64))
  let params : Array[(String, Bytes)] = [("moonredis_vector", vector)]
  for (name, value) in options.params {
    params.push((name, value))
  }
  push_query_tail(args, params, None)
  decode_search(self.command(args), search_default)
}
