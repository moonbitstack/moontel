// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One `/v1/logs` protobuf request body.
pub fn encode_logs(
  records : Array[@log.LogRecord],
  resource~ : @otlp.Resource = @otlp.unknown_service,
  scope~ : @otlp.Scope = @otlp.moonbit_scope,
) -> Bytes {
  let names : Array[String] = []
  for record in records {
    if !names.contains(record.scope) {
      names.push(record.scope)
    }
  }
  let scope_logs : Array[ScopeLogs] = []
  for name in names {
    let one = ScopeLogs::new()
    one.scope = Some(
      scope_message({
        ..scope,
        name: if name == "" {
          scope.name
        } else {
          name
        },
      }),
    )
    fill(
      one.log_records,
      records.filter(record => record.scope == name).map(log_record_message),
      messages(() => LogRecord::new()),
    )
    scope_logs.push(one)
  }
  let resource_logs = ResourceLogs::new()
  resource_logs.resource = Some(resource_message(resource))
  fill(resource_logs.scope_logs, scope_logs, messages(() => ScopeLogs::new()))
  let request = ExportLogsServiceRequest::new()
  fill(
    request.resource_logs,
    [resource_logs],
    messages(() => ResourceLogs::new()),
  )
  encoded(request)
}

///|
fn log_record_message(record : @log.LogRecord) -> LogRecord {
  let message = LogRecord::new()
  match record.time {
    Some(time) => message.set_time_unix_nano(time.reinterpret_as_uint64())
    None => ()
  }
  message.set_severity_number(record.severity.number())
  message.set_severity_text(record.severity_text())
  message.body = Some(any_value(record.body))
  fill(
    message.attributes,
    key_values(record.attributes),
    messages(() => KeyValue::new()),
  )
  if record.dropped > 0 {
    message.set_dropped_attributes_count(record.dropped.reinterpret_as_uint())
  }
  match (record.trace_id, record.span_id) {
    (Some(trace_id), Some(span_id)) => {
      message.set_trace_id(trace_id)
      message.set_span_id(span_id)
      if record.flags != b'\x00' {
        message.set_flags(record.flags.to_int().reinterpret_as_uint())
      }
    }
    _ => ()
  }
  message.set_observed_time_unix_nano(record.observed.reinterpret_as_uint64())
  match record.event_name {
    Some(name) => if name != "" { message.set_event_name(name) }
    None => ()
  }
  message
}
