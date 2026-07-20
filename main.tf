###############################################################################
# Local computation
###############################################################################

locals {
 # Function URL is modeled as a conditional singleton (0-or-1 map), mirroring
 # the aws_internet_gateway pattern in terraform-aws-vpc — keeps the "optional
 # single resource" idiom consistent and avoids count.
 function_url = var.create_function_url ? { this = true }: {}

 # kms_key_arn is only rendered when environment variables are present. The
 # Lambda API silently drops the key when there are no environment variables,
 # which would otherwise surface as perpetual Terraform drift (SCOPE.md).
 environment_kms_key_arn = length(var.environment_variables) > 0 ? var.kms_key_arn: null

 # Whether any timeouts value was supplied (the object defaults to {}).
 timeouts_set = length([for v in values(var.timeouts): v if v != null]) > 0
}

###############################################################################
# Lambda function (keystone)
###############################################################################

resource "aws_lambda_function" "this" {
 function_name = var.function_name
 role = var.role
 package_type = var.package_type
 description = var.description
 architectures = var.architectures

 # Deployment package — package_type discriminates which of these apply.
 image_uri = var.image_uri
 filename = var.filename
 s3_bucket = var.s3_bucket
 s3_key = var.s3_key
 s3_object_version = var.s3_object_version
 handler = var.handler
 runtime = var.runtime
 source_code_hash = var.source_code_hash

 # Zip-package encryption (ignored for Image).
 source_kms_key_arn = var.source_kms_key_arn
 code_signing_config_arn = var.code_signing_config_arn

 # Sizing / concurrency.
 memory_size = var.memory_size
 timeout = var.timeout
 reserved_concurrent_executions = var.reserved_concurrent_executions
 publish = var.publish
 layers = length(var.layers) > 0 ? var.layers: null

 # Environment-variable encryption: only wire the CMK when there are variables.
 kms_key_arn = local.environment_kms_key_arn

 # VPC-attached-function destroy unblock (Hyperplane ENI cleanup lag).
 replace_security_groups_on_destroy = var.replace_security_groups_on_destroy
 replacement_security_group_ids = var.replace_security_groups_on_destroy ? var.replacement_security_group_ids: null

 dynamic "environment" {
 for_each = length(var.environment_variables) > 0 ? [1]: []
 content {
 variables = var.environment_variables
 }
 }

 dynamic "image_config" {
 for_each = var.image_config != null ? [var.image_config]: []
 content {
 entry_point = try(image_config.value.entry_point, null)
 command = try(image_config.value.command, null)
 working_directory = try(image_config.value.working_directory, null)
 }
 }

 dynamic "ephemeral_storage" {
 for_each = var.ephemeral_storage_size != null ? [1]: []
 content {
 size = var.ephemeral_storage_size
 }
 }

 dynamic "dead_letter_config" {
 for_each = var.dead_letter_target_arn != null ? [1]: []
 content {
 target_arn = var.dead_letter_target_arn
 }
 }

 dynamic "tracing_config" {
 for_each = var.tracing_mode != null ? [1]: []
 content {
 mode = var.tracing_mode
 }
 }

 dynamic "vpc_config" {
 for_each = var.vpc_config != null ? [var.vpc_config]: []
 content {
 subnet_ids = vpc_config.value.subnet_ids
 security_group_ids = vpc_config.value.security_group_ids
 ipv6_allowed_for_dual_stack = try(vpc_config.value.ipv6_allowed_for_dual_stack, null)
 }
 }

 dynamic "file_system_config" {
 for_each = var.file_system_config != null ? [var.file_system_config]: []
 content {
 arn = file_system_config.value.arn
 local_mount_path = file_system_config.value.local_mount_path
 }
 }

 dynamic "logging_config" {
 for_each = var.logging_config != null ? [var.logging_config]: []
 content {
 log_format = try(logging_config.value.log_format, "Text")
 application_log_level = try(logging_config.value.application_log_level, null)
 system_log_level = try(logging_config.value.system_log_level, null)
 log_group = try(logging_config.value.log_group, null)
 }
 }

 dynamic "snap_start" {
 for_each = var.snap_start_apply_on != null ? [1]: []
 content {
 apply_on = var.snap_start_apply_on
 }
 }

 dynamic "timeouts" {
 for_each = local.timeouts_set ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }

 tags = var.tags
}

###############################################################################
# Event source mappings (poll-based triggers) — for_each over caller-keyed map
###############################################################################

resource "aws_lambda_event_source_mapping" "this" {
 for_each = var.event_source_mappings

 function_name = aws_lambda_function.this.arn
 event_source_arn = try(each.value.event_source_arn, null)
 enabled = try(each.value.enabled, true)

 batch_size = try(each.value.batch_size, null)
 maximum_batching_window_in_seconds = try(each.value.maximum_batching_window_in_seconds, null)
 starting_position = try(each.value.starting_position, null)
 starting_position_timestamp = try(each.value.starting_position_timestamp, null)
 bisect_batch_on_function_error = try(each.value.bisect_batch_on_function_error, null)
 maximum_record_age_in_seconds = try(each.value.maximum_record_age_in_seconds, null)
 maximum_retry_attempts = try(each.value.maximum_retry_attempts, null)
 parallelization_factor = try(each.value.parallelization_factor, null)
 tumbling_window_in_seconds = try(each.value.tumbling_window_in_seconds, null)
 function_response_types = try(each.value.function_response_types, null)
 topics = try(each.value.topics, null)
 queues = try(each.value.queues, null)
 kms_key_arn = try(each.value.kms_key_arn, null)

 dynamic "filter_criteria" {
 for_each = try(length(each.value.filters), 0) > 0 ? [each.value.filters]: []
 content {
 dynamic "filter" {
 for_each = filter_criteria.value
 content {
 pattern = filter.value
 }
 }
 }
 }

 dynamic "scaling_config" {
 for_each = try(each.value.scaling_config_maximum_concurrency, null) != null ? [1]: []
 content {
 maximum_concurrency = each.value.scaling_config_maximum_concurrency
 }
 }

 dynamic "destination_config" {
 for_each = try(each.value.on_failure_destination_arn, null) != null ? [1]: []
 content {
 on_failure {
 destination_arn = each.value.on_failure_destination_arn
 }
 }
 }

 dynamic "metrics_config" {
 for_each = try(length(each.value.metrics), 0) > 0 ? [1]: []
 content {
 metrics = each.value.metrics
 }
 }

 dynamic "source_access_configuration" {
 for_each = try(each.value.source_access_configurations, [])
 content {
 type = source_access_configuration.value.type
 uri = source_access_configuration.value.uri
 }
 }

 dynamic "document_db_event_source_config" {
 for_each = try(each.value.document_db_event_source_config, null) != null ? [each.value.document_db_event_source_config]: []
 content {
 database_name = document_db_event_source_config.value.database_name
 collection_name = try(document_db_event_source_config.value.collection_name, null)
 full_document = try(document_db_event_source_config.value.full_document, null)
 }
 }

 dynamic "amazon_managed_kafka_event_source_config" {
 for_each = try(each.value.amazon_managed_kafka_event_source_config, null) != null ? [each.value.amazon_managed_kafka_event_source_config]: []
 content {
 consumer_group_id = try(amazon_managed_kafka_event_source_config.value.consumer_group_id, null)
 }
 }

 dynamic "self_managed_kafka_event_source_config" {
 for_each = try(each.value.self_managed_kafka_event_source_config, null) != null ? [each.value.self_managed_kafka_event_source_config]: []
 content {
 consumer_group_id = try(self_managed_kafka_event_source_config.value.consumer_group_id, null)
 }
 }

 dynamic "provisioned_poller_config" {
 for_each = try(each.value.provisioned_poller_config, null) != null ? [each.value.provisioned_poller_config]: []
 content {
 maximum_pollers = try(provisioned_poller_config.value.maximum_pollers, null)
 minimum_pollers = try(provisioned_poller_config.value.minimum_pollers, null)
 }
 }

 tags = merge(var.tags, try(each.value.tags, {}))
}

###############################################################################
# Resource-based invoke permissions — for_each (aws_lambda_permission is NOT taggable)
###############################################################################

resource "aws_lambda_permission" "this" {
 for_each = var.permissions

 function_name = aws_lambda_function.this.function_name
 statement_id = coalesce(try(each.value.statement_id, null), each.key)
 action = try(each.value.action, "lambda:InvokeFunction")
 principal = each.value.principal
 source_arn = try(each.value.source_arn, null)
 source_account = try(each.value.source_account, null)
 principal_org_id = try(each.value.principal_org_id, null)
 event_source_token = try(each.value.event_source_token, null)
 qualifier = try(each.value.qualifier, null)
 function_url_auth_type = try(each.value.function_url_auth_type, null)
}

###############################################################################
# Layer versions published by this module — for_each (NOT taggable)
###############################################################################

resource "aws_lambda_layer_version" "this" {
 for_each = var.layer_versions

 layer_name = coalesce(try(each.value.layer_name, null), each.key)

 filename = try(each.value.filename, null)
 s3_bucket = try(each.value.s3_bucket, null)
 s3_key = try(each.value.s3_key, null)
 s3_object_version = try(each.value.s3_object_version, null)

 compatible_runtimes = try(each.value.compatible_runtimes, null)
 compatible_architectures = try(each.value.compatible_architectures, null)
 description = try(each.value.description, null)
 license_info = try(each.value.license_info, null)
 source_code_hash = try(each.value.source_code_hash, null)
 skip_destroy = try(each.value.skip_destroy, false)
}

###############################################################################
# Function URL (optional singleton — NOT taggable)
###############################################################################

resource "aws_lambda_function_url" "this" {
 for_each = local.function_url

 function_name = aws_lambda_function.this.function_name
 authorization_type = var.function_url_authorization_type
 invoke_mode = var.function_url_invoke_mode
 qualifier = var.function_url_qualifier

 dynamic "cors" {
 for_each = var.function_url_cors != null ? [var.function_url_cors]: []
 content {
 allow_credentials = try(cors.value.allow_credentials, null)
 allow_headers = try(cors.value.allow_headers, null)
 allow_methods = try(cors.value.allow_methods, null)
 allow_origins = try(cors.value.allow_origins, null)
 expose_headers = try(cors.value.expose_headers, null)
 max_age = try(cors.value.max_age, null)
 }
 }
}

###############################################################################
# Aliases — for_each (NOT taggable)
###############################################################################

resource "aws_lambda_alias" "this" {
 for_each = var.aliases

 name = coalesce(try(each.value.name, null), each.key)
 function_name = aws_lambda_function.this.function_name
 function_version = coalesce(try(each.value.function_version, null), aws_lambda_function.this.version)
 description = try(each.value.description, null)

 dynamic "routing_config" {
 for_each = try(length(each.value.additional_version_weights), 0) > 0 ? [each.value.additional_version_weights]: []
 content {
 additional_version_weights = routing_config.value
 }
 }
}
