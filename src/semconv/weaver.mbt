// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Value type tag expected by `SchemaValidator` rules.
#derive(Eq, Debug)
pub(all) enum ValueType {
  Str
  Int
  Double
  Bool
}

///|
pub extend ValueType with Eq::{equal, not_equal}

///|
pub extend ValueType with Debug::{to_repr}

///|
/// One semantic convention finding produced by `SchemaValidator`.
#derive(Eq, Debug)
pub(all) enum Violation {
  /// A deprecated attribute key was used; `replacement` names the current key.
  Deprecated(key~ : String, replacement~ : String)
  /// An attribute carried a value type that disagrees with the convention.
  WrongType(key~ : String, want~ : ValueType, got~ : ValueType)
  /// A required attribute key was absent.
  Missing(key~ : String)
}

///|
pub extend Violation with Eq::{equal, not_equal}

///|
pub extend Violation with Debug::{to_repr}

///|
/// Pure in-process semantic convention validator aligned with OpenTelemetry
/// Weaver live-check rules. Zero dependencies so it runs cleanly on all targets.
pub struct SchemaValidator {
  deprecated : Map[String, String]
  types : Map[String, ValueType]
}

///|
/// Default validator seeded with OpenTelemetry HTTP, RPC, DB, Messaging, and
/// Service stability rules (`v1.30–v1.38`).
pub fn SchemaValidator::new() -> SchemaValidator {
  let deprecated : Map[String, String] = {
    "http.method": http_request_method,
    "http.status_code": http_response_status_code,
    "http.url": url_full,
    "http.scheme": url_scheme,
    "http.target": url_path,
    "http.user_agent": user_agent_original,
    "net.peer.name": server_address,
    "net.peer.port": server_port,
    "net.host.name": server_address,
    "net.host.port": server_port,
    "db.system": db_system_name,
    "db.statement": db_query_text,
    "db.name": db_namespace,
    "deployment.environment": deployment_environment_name,
    "messaging.destination": messaging_destination_name,
  }
  let types : Map[String, ValueType] = Map([])
  types[http_request_method] = Str
  types[http_response_status_code] = Int
  types[http_route] = Str
  types[url_full] = Str
  types[url_path] = Str
  types[url_scheme] = Str
  types[server_address] = Str
  types[server_port] = Int
  types[client_address] = Str
  types[client_port] = Int
  types[rpc_system] = Str
  types[rpc_service] = Str
  types[rpc_method] = Str
  types[rpc_grpc_status_code] = Int
  types[db_system_name] = Str
  types[db_query_text] = Str
  types[service_name] = Str
  types[service_version] = Str
  types[deployment_environment_name] = Str
  { deprecated, types, }
}

///|
/// Validate a list of `(key, value_type)` pairs, optionally checking `required`.
pub fn SchemaValidator::validate(
  self : SchemaValidator,
  attributes : Array[(String, ValueType)],
  required~ : Array[String] = [],
) -> Array[Violation] {
  let findings : Array[Violation] = []
  for pair in attributes {
    let (key, got) = pair
    match self.deprecated.get(key) {
      Some(replacement) => findings.push(Deprecated(key~, replacement~))
      None => ()
    }
    match self.types.get(key) {
      Some(want) if want != got => findings.push(WrongType(key~, want~, got~))
      _ => ()
    }
  }
  for req in required {
    if !attributes.any(pair => pair.0 == req) {
      findings.push(Missing(key=req))
    }
  }
  findings
}
