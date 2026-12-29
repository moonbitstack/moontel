// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// OpenTelemetry RPC tracing helper for `moonrpc` client and server hops.
///
/// Propagates W3C `traceparent`/`tracestate`/`baggage` through `@header.Header`
/// metadata and records spans with `rpc.system`, `rpc.service`, `rpc.method`,
/// and `rpc.grpc.status_code` semantic conventions.
pub struct RpcTracing {
  tracer : @trace.Tracer
  now : () -> Int64
  system : String
}

///|
pub fn RpcTracing::new(
  tracer~ : @trace.Tracer,
  now~ : () -> Int64,
  system~ : String = "grpc",
) -> RpcTracing {
  { tracer, now, system, }
}

///|
/// Start a server span from incoming RPC metadata headers.
pub fn RpcTracing::start_server(
  self : RpcTracing,
  service : String,
  rpc_method : String,
  metadata : Array[@header.Header],
) -> @trace.Span raise @trace.Refused {
  let pairs = metadata.map(h => {
    (@utf8.decode_lossy(h.name[:]), @utf8.decode_lossy(h.value[:]))
  })
  let extracted = @propagate.extract(pairs)
  let name = service + "/" + rpc_method
  let attributes : Array[(String, @trace.Value)] = [
    (@semconv.rpc_system, @trace.Str(self.system)),
    (@semconv.rpc_service, @trace.Str(service)),
    (@semconv.rpc_method, @trace.Str(rpc_method)),
  ]
  match extracted.context {
    Some(parent) =>
      self.tracer.start(
        name,
        parent~,
        kind=@trace.Server,
        at=(self.now)(),
        attributes~,
      )
    None =>
      self.tracer.start(name, kind=@trace.Server, at=(self.now)(), attributes~)
  }
}

///|
/// Start a client span and return it alongside outgoing metadata with injected
/// W3C trace context headers.
pub fn RpcTracing::start_client(
  self : RpcTracing,
  service : String,
  rpc_method : String,
  metadata : Array[@header.Header],
  parent? : @trace.TraceContext,
) -> (@trace.Span, Array[@header.Header]) raise @trace.Refused {
  let name = service + "/" + rpc_method
  let attributes : Array[(String, @trace.Value)] = [
    (@semconv.rpc_system, @trace.Str(self.system)),
    (@semconv.rpc_service, @trace.Str(service)),
    (@semconv.rpc_method, @trace.Str(rpc_method)),
  ]
  let span = self.tracer.start(
    name,
    parent?,
    kind=@trace.Client,
    at=(self.now)(),
    attributes~,
  )
  let injected = @propagate.inject([], {
    context: Some(span.context()),
    baggage: @propagate.empty_baggage,
  })
  let out = metadata.copy()
  for pair in injected {
    out.push(@header.Header::of(pair.0, pair.1))
  }
  (span, out)
}

///|
/// Record the gRPC status code on `span`, mark non-zero statuses as `Error`,
/// and finish the span.
pub fn RpcTracing::finish(
  self : RpcTracing,
  span : @trace.Span,
  grpc_status : Int32,
  message~ : String = "",
) -> Unit {
  span.set_attribute(
    @semconv.rpc_grpc_status_code,
    @trace.Int(grpc_status.to_int64()),
  )
  if grpc_status != 0 {
    let reason = if message != "" {
      message
    } else {
      "gRPC status \{grpc_status}"
    }
    span.set_status(@trace.Error(reason))
  } else {
    span.set_status(@trace.Ok)
  }
  span.finish(at=(self.now)())
}
