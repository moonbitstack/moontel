// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "schema validator catches deprecated keys, wrong types, and missing keys" {
  let validator = SchemaValidator::new()
  let violations = validator.validate(
    [
      ("http.method", Str),
      (http_response_status_code, Str),
      (server_address, Str),
    ],
    required=[http_request_method],
  )
  assert_true(
    violations.contains(
      Deprecated(key="http.method", replacement=http_request_method),
    ),
  )
  assert_true(
    violations.contains(
      WrongType(key=http_response_status_code, want=Int, got=Str),
    ),
  )
  assert_true(violations.contains(Missing(key=http_request_method)))
}

///|
test "schema validator accepts compliant HTTP attributes" {
  let validator = SchemaValidator::new()
  let violations = validator.validate(
    [
      (http_request_method, Str),
      (http_response_status_code, Int),
      (url_path, Str),
      (server_port, Int),
    ],
    required=[http_request_method, http_response_status_code],
  )
  assert_eq(violations.length(), 0)
}
