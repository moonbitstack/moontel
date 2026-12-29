// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// One `/v1/traces` protobuf request body.
pub fn encode_traces(
  spans : Array[@trace.SpanData],
  resource~ : @otlp.Resource = @otlp.unknown_service,
  scope~ : @otlp.Scope = @otlp.moonbit_scope,
) -> Bytes {
  let scope_spans = ScopeSpans::new()
  scope_spans.scope = Some(scope_message(scope))
  fill(scope_spans.spans, spans.map(span_message), messages(() => Span::new()))
  let resource_spans = ResourceSpans::new()
  resource_spans.resource = Some(resource_message(resource))
  fill(
    resource_spans.scope_spans,
    [scope_spans],
    messages(() => ScopeSpans::new()),
  )
  let request = ExportTraceServiceRequest::new()
  fill(
    request.resource_spans,
    [resource_spans],
    messages(() => ResourceSpans::new()),
  )
  encoded(request)
}

///|
fn span_message(span : @trace.SpanData) -> Span {
  let message = Span::new()
  message.set_trace_id(span.context.trace_id)
  message.set_span_id(span.context.span_id)
  match span.parent {
    Some(parent) => message.set_parent_span_id(parent)
    None => ()
  }
  message.set_name(span.name)
  message.set_kind(@otlp.kind_code(span.kind))
  message.set_start_time_unix_nano(span.start.reinterpret_as_uint64())
  message.set_end_time_unix_nano(span.end.reinterpret_as_uint64())
  fill(
    message.attributes,
    key_values(span.attributes),
    messages(() => KeyValue::new()),
  )
  if span.dropped.attributes > 0 {
    message.set_dropped_attributes_count(
      span.dropped.attributes.reinterpret_as_uint(),
    )
  }
  fill(
    message.events,
    span.events.map(event_message),
    messages(() => Span_Event::new()),
  )
  if span.dropped.events > 0 {
    message.set_dropped_events_count(span.dropped.events.reinterpret_as_uint())
  }
  fill(
    message.links,
    span.links.map(link_message),
    messages(() => Span_Link::new()),
  )
  if span.dropped.links > 0 {
    message.set_dropped_links_count(span.dropped.links.reinterpret_as_uint())
  }
  match span.status {
    @trace.Unset => ()
    @trace.Ok => {
      let status = Status::new()
      status.set_code(1)
      message.status = Some(status)
    }
    @trace.Error(reason) => {
      let status = Status::new()
      status.set_code(2)
      if reason != "" {
        status.set_message_field(reason)
      }
      message.status = Some(status)
    }
  }
  if span.context.flags != b'\x00' {
    message.set_flags(span.context.flags.to_int().reinterpret_as_uint())
  }
  message
}

///|
fn event_message(event : @trace.Event) -> Span_Event {
  let message = Span_Event::new()
  message.set_time_unix_nano(event.at.reinterpret_as_uint64())
  message.set_name(event.name)
  fill(
    message.attributes,
    key_values(event.attributes),
    messages(() => KeyValue::new()),
  )
  message
}

///|
fn link_message(link : @trace.Link) -> Span_Link {
  let message = Span_Link::new()
  message.set_trace_id(link.context.trace_id)
  message.set_span_id(link.context.span_id)
  fill(
    message.attributes,
    key_values(link.attributes),
    messages(() => KeyValue::new()),
  )
  message
}
