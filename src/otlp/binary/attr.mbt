// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The binary protobuf encoding of OTLP traces, metrics, and logs.
pub struct Protobuf {}

///|
/// The protobuf encoding, ready to hand to an exporter.
pub let protobuf : &@otlp.Encoding = Protobuf::{ }

///|
impl @otlp.Encoding for Protobuf with fn format(_self) {
  @otlp.BodyFormat::Protobuf
}

///|
impl @otlp.Encoding for Protobuf with fn traces(_self, spans, resource, scope) {
  encode_traces(spans, resource~, scope~)
}

///|
impl @otlp.Encoding for Protobuf with fn logs(_self, records, resource, scope) {
  encode_logs(records, resource~, scope~)
}

///|
impl @otlp.Encoding for Protobuf with fn metrics(
  _self,
  metrics,
  resource,
  scope,
) {
  encode_metrics(metrics, resource~, scope~)
}

///|
impl @otlp.Encoding for Protobuf with fn rejected(_self, body) {
  rejected_in_reply(body)
}

///|
fn[M : @reflect.Message] encoded(message : M) -> Bytes {
  @proto.encode(message) catch {
    refused =>
      abort("moontel built a message the OTLP schema refused: \{refused}")
  }
}

///|
fn[T] fill(
  field : Array[T],
  values : Array[T],
  element : @reflect.Element[T],
) -> Unit {
  @reflect.assign_list(field, @reflect.list_view(values, element), element)
}

///|
fn[T : @reflect.Message] messages(fresh : () -> T) -> @reflect.Element[T] {
  @reflect.message_element(
    value => @reflect.Message(value as &@reflect.Message),
    fresh,
    (value, into) => @proto.merge(value, into),
  )
}

///|
fn resource_message(resource : @otlp.Resource) -> Resource {
  let message = Resource::new()
  fill(
    message.attributes,
    key_values(resource.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn scope_message(scope : @otlp.Scope) -> InstrumentationScope {
  let message = InstrumentationScope::new()
  message.set_name(scope.name)
  match scope.version {
    Some(version) => message.set_version(version)
    None => ()
  }
  fill(
    message.attributes,
    key_values(scope.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn key_values(attributes : Array[(String, @trace.Value)]) -> Array[KeyValue] {
  attributes.map(pair => {
    let message = KeyValue::new()
    message.set_key(pair.0)
    message.value = Some(any_value(pair.1))
    message
  })
}

///|
fn any_value(value : @trace.Value) -> AnyValue {
  let message = AnyValue::new()
  message.value = match value {
    @trace.Str(text) => AnyValue_Value::String_value(text)
    @trace.Bool(flag) => AnyValue_Value::Bool_value(flag)
    @trace.Int(number) => AnyValue_Value::Int_value(number)
    @trace.Double(number) => AnyValue_Value::Double_value(number)
    @trace.Bools(values) =>
      AnyValue_Value::Array_value(
        array_value(values.map(flag => @trace.Bool(flag))),
      )
    @trace.Ints(values) =>
      AnyValue_Value::Array_value(
        array_value(values.map(number => @trace.Int(number))),
      )
    @trace.Doubles(values) =>
      AnyValue_Value::Array_value(
        array_value(values.map(number => @trace.Double(number))),
      )
    @trace.Strs(values) =>
      AnyValue_Value::Array_value(
        array_value(values.map(text => @trace.Str(text))),
      )
  }
  message
}

///|
fn array_value(values : Array[@trace.Value]) -> ArrayValue {
  let message = ArrayValue::new()
  fill(message.values, values.map(any_value), messages(() => AnyValue::new()))
  message
}

///|
fn rejected_in_reply(body : Bytes) -> Int32? {
  let reply = ExportTraceServiceResponse::new()
  @proto.decode(body, reply) catch {
    _ => return None
  }
  match reply.partial_success {
    Some(success) => {
      let count = success.rejected_spans
      Some(if count > 2147483647L { 2147483647 } else { count.to_int() })
    }
    None => None
  }
}

///|
fn register_types() -> Unit {
  register_common_types()
  register_resource_types()
  register_trace_types()
  register_logs_types()
  register_metrics_types()
  register_trace_service_types()
  register_logs_service_types()
  register_metrics_service_types()
}

///|
fn init {
  register_types()
}
