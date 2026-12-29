// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Stable OpenTelemetry RPC semantic convention attributes and metric names.
pub let rpc_system : String = "rpc.system"

///|
pub let rpc_service : String = "rpc.service"

///|
pub let rpc_method : String = "rpc.method"

///|
pub let rpc_grpc_status_code : String = "rpc.grpc.status_code"

///|
pub let rpc_grpc_request_metadata : String = "rpc.grpc.request.metadata"

///|
pub let rpc_message_type : String = "rpc.message.type"

///|
pub let rpc_message_id : String = "rpc.message.id"

///|
pub let rpc_message_compressed_size : String = "rpc.message.compressed_size"

///|
pub let rpc_message_uncompressed_size : String = "rpc.message.uncompressed_size"

///|
pub let rpc_server_duration : String = "rpc.server.duration"

///|
pub let rpc_client_duration : String = "rpc.client.duration"
