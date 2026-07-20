###############################################################################
# Identity
###############################################################################

variable "function_name" {
 description = <<EOT
Unique name of the Lambda function within the account/Region. This is also the
Lambda `id`. FORCE-NEW — changing the name destroys and recreates the function
(and its implicit /aws/lambda/<name> log group). 1-64 characters.
EOT
 type = string

 validation {
 condition = length(var.function_name) >= 1 && length(var.function_name) <= 64
 error_message = "function_name must be 1-64 characters."
 }
}

###############################################################################
# Required arguments
###############################################################################

variable "role" {
 description = <<EOT
ARN of the IAM execution role Lambda assumes at invoke time. REQUIRED. This
module does NOT create the role — wire it from terraform-aws-iam-role (arn output);
its trust policy must allow lambda.amazonaws.com to sts:AssumeRole.

IMPORTANT — iam:PassRole: the Terraform identity applying this module must hold
`iam:PassRole` scoped to THIS exact role ARN, with the condition
`iam:PassedToService = lambda.amazonaws.com`. Without it the very first apply
fails with AccessDenied on iam:PassRole (not on any lambda:* action) — this is
the single most common Lambda-via-Terraform failure. Never wildcard the PassRole
resource.
EOT
 type = string

 validation {
 condition = can(regex("^arn:aws[a-zA-Z-]*:iam::[0-9]{12}:role/.+", var.role))
 error_message = "role must be a valid IAM role ARN (arn:aws:iam::<account>:role/<name>)."
 }
}

###############################################################################
# Deployment package (package_type discriminates the required argument set)
#
# Image (module default): image_uri required.
# Zip: runtime + handler required, plus exactly one code
# source (filename OR s3_bucket/s3_key).
# The cross-field validation below surfaces a mismatch at plan time — the
# provider only enforces filename/image_uri/s3_bucket mutual exclusivity, while
# handler/runtime for Zip are enforced by the AWS API at apply time (see
# SCOPE.md Provider gotchas).
###############################################################################

variable "package_type" {
 description = <<EOT
Deployment package type. "Image" (module default — a container image pinned to an
immutable ECR digest, integrating with terraform-aws-ecr scanning/lifecycle
controls) or "Zip" (a zip archive from a local file or S3). FORCE-NEW —
switching package type replaces the function.
EOT
 type = string
 default = "Image"

 validation {
 condition = contains(["Image", "Zip"], var.package_type)
 error_message = "package_type must be one of: Image, Zip."
 }

 validation {
 condition = (var.package_type == "Image"
 ? var.image_uri != null
: var.runtime != null && var.handler != null && (var.filename != null || var.s3_bucket != null))
 error_message = "For package_type=Image supply image_uri. For package_type=Zip supply runtime, handler, and one of filename or s3_bucket/s3_key."
 }

 validation {
 condition = var.package_type == "Image" || var.image_uri == null
 error_message = "image_uri must not be set when package_type is Zip."
 }
}

variable "image_uri" {
 description = <<EOT
ECR container-image URI (<repo_url>:<tag> or <repo_url>@<digest>) for
package_type=Image. Prefer an immutable @<digest> reference for reproducible,
auditable deployments. Wire the repository from terraform-aws-ecr; the ECR repo
policy must grant the Lambda service pull access. Null for Zip functions.
EOT
 type = string
 default = null
}

variable "image_config" {
 description = <<EOT
Container image ENTRYPOINT/CMD/WORKINGDIR overrides — only valid with
package_type=Image. Null (default) uses the image's own manifest values.

 - entry_point: (Optional) list(string) overriding the image ENTRYPOINT.
 - command: (Optional) list(string) overriding the image CMD.
 - working_directory: (Optional) working directory override.
EOT
 type = object({
 entry_point = optional(list(string))
 command = optional(list(string))
 working_directory = optional(string)
 })
 default = null

 validation {
 condition = var.image_config == null || var.package_type == "Image"
 error_message = "image_config is only valid when package_type is Image."
 }
}

variable "filename" {
 description = "Path to a local.zip deployment package (package_type=Zip). Conflicts with image_uri and s3_bucket. Null (default) unless deploying a local zip."
 type = string
 default = null
}

variable "s3_bucket" {
 description = "S3 bucket holding the.zip deployment package (package_type=Zip). Wire from terraform-aws-s3-bucket. Requires s3_key. Conflicts with filename and image_uri."
 type = string
 default = null
}

variable "s3_key" {
 description = "S3 object key of the.zip deployment package. Required when s3_bucket is set."
 type = string
 default = null
}

variable "s3_object_version" {
 description = "S3 object version of the.zip deployment package. Optional; pins a specific version of the S3 object."
 type = string
 default = null
}

variable "handler" {
 description = "Function entry point (e.g. \"index.handler\") for package_type=Zip. Required for Zip; ignored for Image. Null (default) for Image functions."
 type = string
 default = null
}

variable "runtime" {
 description = <<EOT
Managed runtime identifier for package_type=Zip (e.g. "python3.13", "nodejs20.x",
"java21", "dotnet8", "provided.al2023"). Required for Zip; ignored for Image.
See the AWS Lambda Runtimes documentation for supported values. Null (default)
for Image functions.
EOT
 type = string
 default = null
}

variable "architectures" {
 description = "Instruction set architecture for the function. [\"x86_64\"] (default) or [\"arm64\"] (Graviton — cheaper/greener where the runtime and image support it). Single-element list."
 type = list(string)
 default = ["x86_64"]

 validation {
 condition = length(var.architectures) == 1 && alltrue([for a in var.architectures: contains(["x86_64", "arm64"], a)])
 error_message = "architectures must be a single-element list of either \"x86_64\" or \"arm64\"."
 }
}

variable "layers" {
 description = "List of Lambda Layer version ARNs (maximum 5) to attach to this function. Wire from this module's own layer_version_arns output or a sibling layer. Counts toward the 250 MB unzipped package limit."
 type = list(string)
 default = []

 validation {
 condition = length(var.layers) <= 5
 error_message = "A Lambda function can attach at most 5 layers."
 }
}

variable "source_code_hash" {
 description = "Base64 SHA-256 of the deployment package, used to trigger updates when code changes (Zip). Null (default) lets Terraform compute it from filename where possible."
 type = string
 default = null
}

variable "source_kms_key_arn" {
 description = "ARN of a customer-managed KMS key used to encrypt the function's.zip deployment package (Zip only). Wire from terraform-aws-kms (arn). Null (default) uses an AWS-managed key. Ignored for Image functions."
 type = string
 default = null
}

variable "code_signing_config_arn" {
 description = "ARN of an aws_lambda_code_signing_config to enforce signed deployment packages (Zip only). Null (default) does not require code signing. Owned/created outside this module; consumed by reference."
 type = string
 default = null
}

###############################################################################
# Runtime configuration
###############################################################################

variable "description" {
 description = "Human-readable description of what the function does. Null (default) leaves it unset."
 type = string
 default = null
}

variable "memory_size" {
 description = "Memory (MB) allocated to the function at runtime; CPU scales proportionally. 128-10240 (AWS allows up to 10240 MB). Defaults to 128."
 type = number
 default = 128

 validation {
 condition = var.memory_size >= 128 && var.memory_size <= 10240
 error_message = "memory_size must be between 128 and 10240 MB."
 }
}

variable "timeout" {
 description = "Maximum execution time (seconds) before Lambda terminates the invocation. 1-900. Defaults to 3."
 type = number
 default = 3

 validation {
 condition = var.timeout >= 1 && var.timeout <= 900
 error_message = "timeout must be between 1 and 900 seconds."
 }
}

variable "ephemeral_storage_size" {
 description = "Size of the function's /tmp ephemeral storage (MB). 512-10240. Null (default) uses the AWS default of 512 MB."
 type = number
 default = null

 validation {
 condition = var.ephemeral_storage_size == null || try(var.ephemeral_storage_size >= 512 && var.ephemeral_storage_size <= 10240, false)
 error_message = "ephemeral_storage_size must be between 512 and 10240 MB."
 }
}

variable "reserved_concurrent_executions" {
 description = <<EOT
Reserved concurrency for this function. Null (default) leaves the function
unreserved (provider default -1 — draws from the shared account pool). A positive
value caps blast radius but reduces the unreserved pool available to every other
function in the account/Region. 0 is a valid "kill switch" that disables the
function entirely (no invocation succeeds). Coordinate before setting a large
reservation.
EOT
 type = number
 default = null

 validation {
 condition = var.reserved_concurrent_executions == null || try(var.reserved_concurrent_executions >= 0, false)
 error_message = "reserved_concurrent_executions must be null (unreserved) or a non-negative integer (0 disables the function)."
 }
}

variable "publish" {
 description = "Whether to publish a new immutable version on each code/config change. Defaults to false ($LATEST only). Set true to use aliases / version-pinned integrations for controlled rollout."
 type = bool
 default = false
}

###############################################################################
# Encryption — environment variables
#
# kms_key_arn is rendered by the module ONLY when environment_variables is
# non-empty: the Lambda API silently drops the key when there are no environment
# variables, which would otherwise show as perpetual Terraform drift (SCOPE.md).
###############################################################################

variable "environment_variables" {
 description = <<EOT
Map of environment variables passed to the function at runtime. Defaults to {}
(none). Lambda always encrypts environment variables at rest — with kms_key_arn
when supplied, otherwise with an AWS-managed service key. Never place secrets
here in plaintext for PII/privacy-regulation workloads; reference terraform-aws-secrets-manager /
terraform-aws-ssm parameters and resolve at runtime instead.
EOT
 type = map(string)
 default = {}
}

variable "kms_key_arn" {
 description = <<EOT
ARN of a customer-managed KMS key used to encrypt environment variables at rest.
Wire from terraform-aws-kms (arn). Null (default) uses the AWS-managed Lambda service
key (still encrypted, just not customer-controlled/auditable). Only applied when
environment_variables is non-empty (see the module note above). The CMK's key
policy must independently allow the Lambda EXECUTION ROLE to kms:Decrypt — the
Terraform identity's permissions are not sufficient at invoke time.
EOT
 type = string
 default = null
}

###############################################################################
# Networking (VPC placement) — optional
###############################################################################

variable "vpc_config" {
 description = <<EOT
Optional VPC placement. Null (default) runs the function outside any VPC (no
ENIs — often the more secure and faster-cold-start choice for event processing
that needs no private-resource access). Supply an object to attach the function
to private subnets for access to RDS/ElastiCache/internal endpoints. Wire
subnet_ids from terraform-aws-vpc and security_group_ids from
terraform-aws-security-group.

 - subnet_ids: (Required) private subnet IDs.
 - security_group_ids: (Required) security group IDs.
 - ipv6_allowed_for_dual_stack: (Optional) allow outbound IPv6. Default false.
EOT
 type = object({
 subnet_ids = list(string)
 security_group_ids = list(string)
 ipv6_allowed_for_dual_stack = optional(bool, false)
 })
 default = null
}

variable "replace_security_groups_on_destroy" {
 description = <<EOT
Whether to swap the function onto disposable replacement security groups before
destruction, to unblock the well-known VPC-attached-Lambda ENI cleanup delay
(Hyperplane ENIs can lag by minutes, blocking dependent SG/subnet deletes).
Defaults to false. When true, replacement_security_group_ids is required.
EOT
 type = bool
 default = false
}

variable "replacement_security_group_ids" {
 description = "Security group IDs to move the function onto during destroy when replace_security_groups_on_destroy is true. Ignored otherwise."
 type = list(string)
 default = null

 validation {
 condition = var.replace_security_groups_on_destroy == false || (var.replacement_security_group_ids != null && length(var.replacement_security_group_ids) > 0)
 error_message = "replacement_security_group_ids must be supplied when replace_security_groups_on_destroy is true."
 }
}

###############################################################################
# Reliability & observability — optional
###############################################################################

variable "dead_letter_target_arn" {
 description = <<EOT
ARN of an SQS queue or SNS topic to receive asynchronous-invocation failure
events. Presence of this ARN is the switch — there is no separate enable flag.
Wire from terraform-aws-sqs / terraform-aws-sns. Null (default) runs without
a DLQ (failures visible only via CloudWatch metrics). The execution role must be
granted sqs:SendMessage / sns:Publish on the target (out of scope here).
EOT
 type = string
 default = null
}

variable "tracing_mode" {
 description = <<EOT
AWS X-Ray tracing mode. Null (default) leaves tracing unset (PassThrough
behavior — trace only if upstream sampled). "Active" makes Lambda sample and
instrument every invocation (recommended for production observability; incurs
per-trace cost). Valid: PassThrough, Active.
EOT
 type = string
 default = null

 validation {
 condition = var.tracing_mode == null || contains(["PassThrough", "Active"], coalesce(var.tracing_mode, "PassThrough"))
 error_message = "tracing_mode must be one of: PassThrough, Active."
 }
}

variable "logging_config" {
 description = <<EOT
Advanced CloudWatch logging configuration. Null (default) uses Lambda's implicit
plain-text logging to /aws/lambda/<function_name>. Supply an object to emit
structured JSON logs, set log levels, or send logs to a caller-managed log group
(wire log_group from terraform-aws-cloudwatch-log-group for retention + CMK
encryption).

 - log_format: (Optional) "Text" (default) or "JSON".
 - application_log_level: (Optional) TRACE|DEBUG|INFO|WARN|ERROR|FATAL — only with JSON.
 - system_log_level: (Optional) DEBUG|INFO|WARN — only with JSON.
 - log_group: (Optional) target CloudWatch Log Group name.
EOT
 type = object({
 log_format = optional(string, "Text")
 application_log_level = optional(string)
 system_log_level = optional(string)
 log_group = optional(string)
 })
 default = null

 validation {
 condition = var.logging_config == null || contains(["Text", "JSON"], try(var.logging_config.log_format, "Text"))
 error_message = "logging_config.log_format must be one of: Text, JSON."
 }
}

variable "file_system_config" {
 description = <<EOT
Optional Amazon EFS mount. Null (default) attaches no file system. Supply to
mount an EFS access point at a local path (requires vpc_config in the same
subnets as the EFS mount targets). Wire arn from terraform-aws-efs (access-point
ARN).

 - arn: (Required) EFS access-point ARN.
 - local_mount_path: (Required) mount path inside the function, must start with /mnt/.
EOT
 type = object({
 arn = string
 local_mount_path = string
 })
 default = null
}

variable "snap_start_apply_on" {
 description = <<EOT
Lambda SnapStart mode. Null (default) leaves SnapStart off. "PublishedVersions"
enables SnapStart on published versions (faster cold starts for supported
runtimes — currently Java, and to a lesser extent Python/.NET). Requires
publish=true to be meaningful. Valid: PublishedVersions.
EOT
 type = string
 default = null

 validation {
 condition = var.snap_start_apply_on == null || var.snap_start_apply_on == "PublishedVersions"
 error_message = "snap_start_apply_on must be null or \"PublishedVersions\"."
 }
}

###############################################################################
# Function URL (conditional singleton — disabled by default)
###############################################################################

variable "create_function_url" {
 description = <<EOT
Whether to create a dedicated HTTPS invoke endpoint (aws_lambda_function_url) for
the function. Defaults to false. A function URL is always internet-reachable —
IAM auth gates WHO can invoke, not network exposure, and there is no way to
restrict it to a VPC (use API Gateway + VPC Link for network isolation). Enable
only with a deliberate exposure decision.
EOT
 type = bool
 default = false
}

variable "function_url_authorization_type" {
 description = <<EOT
Auth model for the function URL when create_function_url is true. "AWS_IAM"
(default — every request must be SigV4-signed by a principal you grant
lambda:InvokeFunctionUrl) or "NONE" (PUBLIC, UNAUTHENTICATED). "NONE" is a
secure-by-default OPT-OUT that requires a documented regulated-industry exception, and
creates a dangling public invoke grant that AWS does NOT remove on destroy — do
not use for PII-bearing workloads. Valid: AWS_IAM, NONE.
EOT
 type = string
 default = "AWS_IAM"

 validation {
 condition = contains(["AWS_IAM", "NONE"], var.function_url_authorization_type)
 error_message = "function_url_authorization_type must be one of: AWS_IAM, NONE."
 }
}

variable "function_url_invoke_mode" {
 description = "Invoke mode for the function URL: \"BUFFERED\" (default behavior) or \"RESPONSE_STREAM\" (streamed responses). Null (default) uses the provider default (BUFFERED)."
 type = string
 default = null

 validation {
 condition = var.function_url_invoke_mode == null || contains(["BUFFERED", "RESPONSE_STREAM"], coalesce(var.function_url_invoke_mode, "BUFFERED"))
 error_message = "function_url_invoke_mode must be one of: BUFFERED, RESPONSE_STREAM."
 }
}

variable "function_url_qualifier" {
 description = "Alias name or version the function URL targets. Null (default) targets $LATEST (the unqualified function)."
 type = string
 default = null
}

variable "function_url_cors" {
 description = <<EOT
Optional CORS configuration for the function URL. Null (default) applies no CORS.

 - allow_credentials: (Optional) bool.
 - allow_headers: (Optional) list(string).
 - allow_methods: (Optional) list(string) — e.g. ["GET","POST"] or ["*"].
 - allow_origins: (Optional) list(string) — avoid ["*"] for authenticated endpoints.
 - expose_headers: (Optional) list(string).
 - max_age: (Optional) number (seconds) to cache preflight.
EOT
 type = object({
 allow_credentials = optional(bool)
 allow_headers = optional(list(string))
 allow_methods = optional(list(string))
 allow_origins = optional(list(string))
 expose_headers = optional(list(string))
 max_age = optional(number)
 })
 default = null
}

###############################################################################
# Child collections (for_each over caller-keyed maps — never count)
###############################################################################

variable "event_source_mappings" {
 description = <<EOT
Poll-based event source mappings keyed by a stable caller name. Each entry is one
aws_lambda_event_source_mapping wiring an SQS queue, Kinesis/DynamoDB stream, MSK
topic, self-managed Kafka, Amazon MQ, or DocumentDB change stream to this
function. Wire event_source_arn from the owning sibling module
(terraform-aws-sqs/-kinesis-stream/-dynamodb/-msk/-mq). The EXECUTION ROLE (not the
Terraform identity) must hold the poll/read permissions for the source.

Per-mapping fields (all optional except where the source requires them):
 - event_source_arn: ARN of the source (required for all except self-managed Kafka).
 - enabled: (Optional) start enabled. Default true.
 - batch_size / maximum_batching_window_in_seconds: batching controls.
 - starting_position / starting_position_timestamp: TRIM_HORIZON|LATEST|AT_TIMESTAMP (stream sources).
 - bisect_batch_on_function_error / maximum_record_age_in_seconds /
 maximum_retry_attempts / parallelization_factor / tumbling_window_in_seconds: stream tuning.
 - function_response_types: (Optional) ["ReportBatchItemFailures"] for partial-batch responses.
 - topics / queues: MSK/Kafka topics / Amazon MQ queues.
 - kms_key_arn: (Optional) CMK for filter-criteria encryption.
 - filters: (Optional) list of event-filter pattern strings (filter_criteria).
 - scaling_config_maximum_concurrency: (Optional) SQS max concurrency.
 - on_failure_destination_arn: (Optional) stream/Kafka on-failure destination (destination_config).
 - metrics: (Optional) ["EventCount"] enhanced metrics (metrics_config).
 - source_access_configurations: (Optional) auth/network for self-managed Kafka/MQ.
 - amazon_managed_kafka_event_source_config / self_managed_kafka_event_source_config: consumer group id.
 - document_db_event_source_config: DocumentDB change-stream config.
 - provisioned_poller_config: (Optional) provisioned mode min/max pollers.
 - tags: (Optional) merged over module tags.
EOT
 type = map(object({
 event_source_arn = optional(string)
 enabled = optional(bool, true)
 batch_size = optional(number)
 maximum_batching_window_in_seconds = optional(number)
 starting_position = optional(string)
 starting_position_timestamp = optional(string)
 bisect_batch_on_function_error = optional(bool)
 maximum_record_age_in_seconds = optional(number)
 maximum_retry_attempts = optional(number)
 parallelization_factor = optional(number)
 tumbling_window_in_seconds = optional(number)
 function_response_types = optional(list(string))
 topics = optional(set(string))
 queues = optional(list(string))
 kms_key_arn = optional(string)
 filters = optional(list(string))
 scaling_config_maximum_concurrency = optional(number)
 on_failure_destination_arn = optional(string)
 metrics = optional(list(string))
 source_access_configurations = optional(list(object({
 type = string
 uri = string
 })), [])
 amazon_managed_kafka_event_source_config = optional(object({
 consumer_group_id = optional(string)
 }))
 self_managed_kafka_event_source_config = optional(object({
 consumer_group_id = optional(string)
 }))
 document_db_event_source_config = optional(object({
 database_name = string
 collection_name = optional(string)
 full_document = optional(string)
 }))
 provisioned_poller_config = optional(object({
 maximum_pollers = optional(number)
 minimum_pollers = optional(number)
 }))
 tags = optional(map(string), {})
 }))
 default = {}
}

variable "permissions" {
 description = <<EOT
Resource-based policy statements (aws_lambda_permission) granting invoke rights,
keyed by a stable caller name (used as the default statement_id). Each entry lets
an AWS service, account, or organization invoke the function. NOTE:
aws_lambda_permission is NOT taggable — no tags are wired to it.

Per-permission fields:
 - principal: (Required) service principal (e.g. "s3.amazonaws.com") or account/ARN.
 - action: (Optional) default "lambda:InvokeFunction". Use "lambda:InvokeFunctionUrl" for function-URL grants.
 - statement_id: (Optional) defaults to the map key.
 - source_arn: (Optional) ARN of the invoking resource (bucket/rule/topic).
 - source_account: (Optional) restrict to an account.
 - principal_org_id: (Optional) restrict to an AWS Organization.
 - event_source_token: (Optional) Alexa Smart Home token.
 - qualifier: (Optional) alias/version this grant applies to.
 - function_url_auth_type: (Optional) "AWS_IAM"|"NONE" — required for function-URL invoke grants.
EOT
 type = map(object({
 principal = string
 action = optional(string, "lambda:InvokeFunction")
 statement_id = optional(string)
 source_arn = optional(string)
 source_account = optional(string)
 principal_org_id = optional(string)
 event_source_token = optional(string)
 qualifier = optional(string)
 function_url_auth_type = optional(string)
 }))
 default = {}
}

variable "layer_versions" {
 description = <<EOT
Lambda layer versions (aws_lambda_layer_version) OWNED and published by this
module call, keyed by a stable caller name (the default layer_name). Distinct
from var.layers, which ATTACHES existing layer ARNs to the function. NOTE:
aws_lambda_layer_version is NOT taggable — no tags are wired. Each version is
immutable; changing its contents publishes a new version.

Per-layer fields:
 - layer_name: (Optional) defaults to the map key. FORCE-NEW.
 - filename / s3_bucket + s3_key + s3_object_version: the layer code source.
 - compatible_runtimes: (Optional) list of runtimes the layer supports.
 - compatible_architectures: (Optional) ["x86_64"] and/or ["arm64"].
 - description / license_info: (Optional) metadata.
 - source_code_hash: (Optional) update trigger.
 - skip_destroy: (Optional) keep old versions on destroy (they stay
 billed and Terraform-orphaned). Default false.
EOT
 type = map(object({
 layer_name = optional(string)
 filename = optional(string)
 s3_bucket = optional(string)
 s3_key = optional(string)
 s3_object_version = optional(string)
 compatible_runtimes = optional(list(string))
 compatible_architectures = optional(list(string))
 description = optional(string)
 license_info = optional(string)
 source_code_hash = optional(string)
 skip_destroy = optional(bool, false)
 }))
 default = {}
}

variable "aliases" {
 description = <<EOT
Named aliases (aws_lambda_alias) pointing at published versions for traffic
shifting / blue-green rollout, keyed by a stable caller name (the default alias
name). Requires publish=true (or an explicit function_version) — an alias cannot
point at $LATEST. NOTE: aws_lambda_alias is NOT taggable — no tags are wired.

Per-alias fields:
 - name: (Optional) defaults to the map key.
 - function_version: (Optional) defaults to the latest published version
 of this function. Set explicitly to pin a version.
 - description: (Optional).
 - additional_version_weights: (Optional) map(version => weight) for weighted
 (canary) routing, e.g. { "2" = 0.1 }.
EOT
 type = map(object({
 name = optional(string)
 function_version = optional(string)
 description = optional(string)
 additional_version_weights = optional(map(number))
 }))
 default = {}
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to all taggable resources created by this module. Within
this composite only the Lambda function and its event source mappings are
taggable in the provider schema — aws_lambda_permission, aws_lambda_layer_version,
aws_lambda_function_url, and aws_lambda_alias carry no tags attribute. These merge
with provider-level default_tags; resource tags win on key conflict. Per-mapping
tags merge over these. The computed tags_all output reflects the merged set on the
function.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = "Optional Terraform operation timeouts for the Lambda function (e.g. { create = \"10m\" })."
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
