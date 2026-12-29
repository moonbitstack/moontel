// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub using @meter {type Resource, type Scope, moonbit_scope, unknown_service}

///|
fn write_resource(w : JsonWriter, resource : Resource) -> Unit {
  w.open_object()
  if !resource.attributes.is_empty() {
    w.name("attributes")
    write_attributes(w, resource.attributes)
  }
  w.close_object()
}

///|
fn write_scope(w : JsonWriter, scope : Scope) -> Unit {
  w.open_object()
  w.name("name")
  w.string(scope.name)
  match scope.version {
    Some(version) => {
      w.name("version")
      w.string(version)
    }
    None => ()
  }
  if !scope.attributes.is_empty() {
    w.name("attributes")
    write_attributes(w, scope.attributes)
  }
  w.close_object()
}
