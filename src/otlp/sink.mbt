// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub using @meter {trait MetricSink, type MetricRecorder}

///|
/// The exporter is a sink: a program that instruments with the meter hands it the
/// same exporter it already uses for spans and logs, and no second queue appears.
pub impl @meter.MetricSink for MetricsExporter with fn accept(self, metric) {
  self.record(metric)
}

///|
pub extend MetricsExporter with @meter.MetricSink::{accept}
