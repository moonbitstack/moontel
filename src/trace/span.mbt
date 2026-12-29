// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The span a caller holds: an identity fixed at creation, and fields that fill in
/// until it is finished.
pub struct Span {
  context : TraceContext
  parent : Bytes?
  kind : SpanKind
  start : Int64
  recording : Bool
  sink : &Sink
  limits : Limits
  span_name : Ref[String]
  attribute_list : Ref[Array[(String, Value)]]
  event_list : Ref[Array[Event]]
  link_list : Ref[Array[Link]]
  span_status : Ref[Status]
  end_time : Ref[Int64?]
  dropped : Ref[Dropped]
}

///|
/// The identity of the span.
pub fn Span::context(self : Span) -> TraceContext {
  self.context
}

///|
/// Whether the span is collecting anything: false after it ends, and false for a
/// span the sampler dropped.
pub fn Span::is_recording(self : Span) -> Bool {
  self.recording && self.end_time.val is None
}

///|
/// Whether the span has been finished.
pub fn Span::is_ended(self : Span) -> Bool {
  self.end_time.val is Some(_)
}

///|
/// The name the span carries now.
pub fn Span::name(self : Span) -> String {
  self.span_name.val
}

///|
/// A copy of the attributes set so far, in the order their keys first appeared.
pub fn Span::attributes(self : Span) -> Array[(String, Value)] {
  self.attribute_list.val.copy()
}

///|
/// A copy of the events added so far, in the order they were added.
pub fn Span::events(self : Span) -> Array[Event] {
  self.event_list.val.copy()
}

///|
/// A copy of the links added so far.
pub fn Span::links(self : Span) -> Array[Link] {
  self.link_list.val.copy()
}

///|
/// The status as it stands: `Unset` until a caller sets one.
pub fn Span::status(self : Span) -> Status {
  self.span_status.val
}

///|
/// Set one attribute. A key already present is overwritten in place.
pub fn Span::set_attribute(self : Span, key : String, value : Value) -> Unit {
  self.set_attributes([(key, value)])
}

///|
/// Set several attributes at once.
pub fn Span::set_attributes(
  self : Span,
  attributes : Array[(String, Value)],
) -> Unit {
  guard self.is_recording() else { return }
  let kept = self.attribute_list.val
  let mut dropped = self.dropped.val
  for attribute in attributes {
    let value = truncate(attribute.1, self.limits.attribute_value_length)
    let mut at = None
    for i, existing in kept {
      if existing.0 == attribute.0 {
        at = Some(i)
        break
      }
    }
    match at {
      Some(i) => kept[i] = (attribute.0, value)
      None =>
        if kept.length() < self.limits.attributes {
          kept.push((attribute.0, value))
        } else {
          dropped = { ..dropped, attributes: dropped.attributes + 1, }
        }
    }
  }
  self.dropped.val = dropped
}

///|
/// Add an event.
pub fn Span::add_event(
  self : Span,
  name : String,
  attributes~ : Array[(String, Value)] = [],
  at~ : Int64,
) -> Unit {
  guard self.is_recording() else { return }
  let events = self.event_list.val
  if events.length() >= self.limits.events {
    let dropped = self.dropped.val
    self.dropped.val = { ..dropped, events: dropped.events + 1, }
    return
  }
  let kept : Array[(String, Value)] = []
  for attribute in attributes {
    if kept.length() >= self.limits.attributes_per_event {
      break
    }
    kept.push(
      (attribute.0, truncate(attribute.1, self.limits.attribute_value_length)),
    )
  }
  events.push({ name, at, attributes: kept, })
}

///|
/// Record an error the way OpenTelemetry's exception conventions ask.
pub fn Span::record_exception(
  self : Span,
  message~ : String,
  at~ : Int64,
  type_~ : String = "",
  stacktrace~ : String = "",
  attributes~ : Array[(String, Value)] = [],
) -> Unit {
  let own : Array[(String, Value)] = []
  if type_ != "" {
    own.push(("exception.type", Str(type_)))
  }
  own.push(("exception.message", Str(message)))
  if stacktrace != "" {
    own.push(("exception.stacktrace", Str(stacktrace)))
  }
  for attribute in attributes {
    let mut at = None
    for i, existing in own {
      if existing.0 == attribute.0 {
        at = Some(i)
        break
      }
    }
    match at {
      Some(i) => own[i] = attribute
      None => own.push(attribute)
    }
  }
  self.add_event("exception", attributes=own, at~)
}

///|
/// Set the status, judged against the order `Ok` above `Error` above `Unset`.
pub fn Span::set_status(self : Span, status : Status) -> Unit {
  guard self.is_recording() else { return }
  let current = self.span_status.val
  self.span_status.val = match (current, status) {
    (Ok, _) => Ok
    (_, Unset) => current
    _ => status
  }
}

///|
/// Rename the span.
pub fn Span::set_name(self : Span, name : String) -> Unit {
  guard self.is_recording() else { return }
  self.span_name.val = name
}

///|
/// Add a link to another span after creation.
pub fn Span::add_link(self : Span, link : Link) -> Unit {
  guard self.is_recording() else { return }
  let links = self.link_list.val
  if links.length() >= self.limits.links {
    let dropped = self.dropped.val
    self.dropped.val = { ..dropped, links: dropped.links + 1, }
    return
  }
  links.push(link)
}

///|
/// Finish the span at `at`, handing it to the sink once.
pub fn Span::finish(self : Span, at~ : Int64) -> Unit {
  guard self.end_time.val is None else { return }
  self.end_time.val = Some(at)
  guard self.recording else { return }
  self.sink.accept({
    context: self.context,
    parent: self.parent,
    name: self.span_name.val,
    kind: self.kind,
    start: self.start,
    end: at,
    attributes: self.attribute_list.val.copy(),
    events: self.event_list.val.copy(),
    links: self.link_list.val.copy(),
    status: self.span_status.val,
    dropped: self.dropped.val,
  })
}

///|
fn truncate(value : Value, limit : Int32?) -> Value {
  match (value, limit) {
    (Str(s), Some(n)) if s.length() > n =>
      Str(s.exact_view(start=0, end=n).to_owned())
    (Strs(xs), Some(n)) =>
      Strs(
        xs.map(s => {
          if s.length() > n {
            s.exact_view(start=0, end=n).to_owned()
          } else {
            s
          }
        }),
      )
    _ => value
  }
}

///|
fn Span::new(
  context : TraceContext,
  parent : Bytes?,
  kind : SpanKind,
  start : Int64,
  name : String,
  recording : Bool,
  sink : &Sink,
  limits : Limits,
) -> Span {
  {
    context,
    parent,
    kind,
    start,
    recording,
    sink,
    limits,
    span_name: Ref(name),
    attribute_list: Ref([]),
    event_list: Ref([]),
    link_list: Ref([]),
    span_status: Ref(Unset),
    end_time: Ref(None),
    dropped: Ref(dropped_nothing),
  }
}
