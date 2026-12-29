// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// What one flush did, counted in records.
#derive(Eq, Debug)
pub(all) struct Report {
  delivered : Int32
  rejected : Int32
  dropped : Int32
  attempts : Int32
}

///|
pub extend Report with Eq::{equal, not_equal}

///|
pub extend Report with Debug::{to_repr}

///|
/// Everything one exporter has done since it was made.
#derive(Eq, Debug)
pub(all) struct Stats {
  delivered : Int64
  rejected : Int64
  dropped : Int64
  refused : Int64
  requests : Int64
}

///|
pub extend Stats with Eq::{equal, not_equal}

///|
pub extend Stats with Debug::{to_repr}

///|
/// Nothing sent yet.
pub let no_stats : Stats = {
  delivered: 0L,
  rejected: 0L,
  dropped: 0L,
  refused: 0L,
  requests: 0L,
}

///|
/// Signal-agnostic export engine: queue, batching, retry/backoff, and optional
/// offline spool persistence.
pub struct Outbox[T] {
  transport : &Transport
  url : String
  headers : Array[(String, String)]
  encode : (Array[T]) -> Bytes
  encoding : &Encoding
  policy : BatchPolicy
  limits : BodyLimits
  backoff : Backoff
  attempts : Int32
  pause : async (Int64) -> Unit
  now : () -> Int64
  rand : (Int32) -> Bytes
  batch : Batch[T]
  lock : @async.Mutex
  stats : Ref[Stats]
  spool : &Spool?
}

///|
fn[T] Outbox::enqueue(self : Outbox[T], item : T) -> Unit {
  self.batch.push(item, at=(self.now)())
}

///|
fn[T] Outbox::waiting(self : Outbox[T]) -> Int32 {
  self.batch.len()
}

///|
fn[T] Outbox::stats(self : Outbox[T]) -> Stats {
  {
    ..self.stats.val,
    refused: self.stats.val.refused + self.batch.dropped().to_int64(),
  }
}

///|
async fn[T] Outbox::flush_all(self : Outbox[T]) -> Report {
  self.lock.acquire()
  self.drain_spool()
  let items = self.batch.take_all(at=(self.now)())
  let report = self.send_all(items)
  self.lock.release()
  report
}

///|
async fn[T] Outbox::flush_due(self : Outbox[T]) -> Report {
  self.lock.acquire()
  self.drain_spool()
  let items = self.batch.due(at=(self.now)())
  let report = self.send_all(items)
  self.lock.release()
  report
}

///|
/// Replay any previously spooled request bodies before sending new batches.
async fn[T] Outbox::drain_spool(self : Outbox[T]) -> Unit {
  match self.spool {
    None => ()
    Some(spool) => {
      let count = spool.len()
      let mut i = 0
      while i < count {
        match spool.pop() {
          None => return
          Some(body) => {
            let request : Request = {
              url: self.url,
              headers: self.headers,
              body,
            }
            let outcome = Ok(self.transport.send(request)) catch {
              error => Err(error)
            }
            match outcome {
              Ok(reply) if verdict(reply.status) is Accepted => i = i + 1
              _ => {
                spool.push(body) |> ignore
                return
              }
            }
          }
        }
      }
    }
  }
}

///|
async fn[T] Outbox::send_all(self : Outbox[T], items : Array[T]) -> Report {
  let mut report : Report = {
    delivered: 0,
    rejected: 0,
    dropped: 0,
    attempts: 0,
  }
  if items.is_empty() {
    return report
  }
  let size = self.policy.batch
  let mut index = 0
  while index < items.length() {
    let chunk : Array[T] = []
    let mut taken = 0
    while index < items.length() && taken < size {
      chunk.push(items[index])
      index = index + 1
      taken = taken + 1
    }
    let part = self.send_one(chunk)
    report = {
      delivered: report.delivered + part.delivered,
      rejected: report.rejected + part.rejected,
      dropped: report.dropped + part.dropped,
      attempts: report.attempts + part.attempts,
    }
  }
  report
}

///|
async fn[T] Outbox::send_one(self : Outbox[T], chunk : Array[T]) -> Report {
  let count = chunk.length()
  let mut report : Report = {
    delivered: 0,
    rejected: 0,
    dropped: 0,
    attempts: 0,
  }
  if count == 0 {
    return report
  }
  let request : Request = {
    url: self.url,
    headers: self.headers,
    body: (self.encode)(chunk),
  }
  if request.body.length() > self.limits.request {
    report = { ..report, dropped: count, }
    self.count(report, 0L)
    return report
  }
  let deadline = (self.now)() + self.policy.timeout
  let mut pending = true
  while pending {
    report = { ..report, attempts: report.attempts + 1, }
    let answer = Ok(self.transport.send(request)) catch { error => Err(error) }
    let wait = match answer {
      Ok(reply) =>
        if reply.body.length() > self.limits.response {
          report = { ..report, dropped: report.dropped + count, }
          None
        } else {
          match verdict(reply.status) {
            Accepted => {
              let rejected = self.encoding.rejected(reply.body).unwrap_or(0)
              report = {
                ..report,
                delivered: report.delivered + count - rejected,
                rejected: report.rejected + rejected,
              }
              None
            }
            Rejected => {
              report = { ..report, rejected: report.rejected + count, }
              None
            }
            Retry => Some(self.backoff_wait(reply, report.attempts))
          }
        }
      Err(_) => Some(self.backoff.delay(report.attempts, self.rand))
    }
    match wait {
      None => pending = false
      Some(wait) =>
        if report.attempts >= self.attempts || (self.now)() + wait > deadline {
          match self.spool {
            Some(spool) if spool.push(request.body) => ()
            _ => report = { ..report, dropped: report.dropped + count, }
          }
          pending = false
        } else {
          (self.pause)(wait)
        }
    }
  }
  self.count(report, 1L)
  report
}

///|
fn[T] Outbox::count(
  self : Outbox[T],
  report : Report,
  requests : Int64,
) -> Unit {
  let stats = self.stats.val
  self.stats.val = {
    delivered: stats.delivered + report.delivered.to_int64(),
    rejected: stats.rejected + report.rejected.to_int64(),
    dropped: stats.dropped + report.dropped.to_int64(),
    refused: stats.refused,
    requests: stats.requests + requests,
  }
}

///|
fn[T] Outbox::backoff_wait(
  self : Outbox[T],
  reply : Reply,
  attempt : Int32,
) -> Int64 {
  match reply.retry_after(now=(self.now)()) {
    Some(wait) => wait
    None => self.backoff.delay(attempt, self.rand)
  }
}

///|
async fn pause_milliseconds(milliseconds : Int64) -> Unit {
  @async.sleep(milliseconds.to_int())
}

///|
fn signal_url(endpoint : String, path : String) -> String {
  if endpoint.has_suffix("/") {
    endpoint.exact_view(start=0, end=endpoint.length() - 1).to_owned() + path
  } else {
    endpoint + path
  }
}
