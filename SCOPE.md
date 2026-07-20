# terraform-aws-lambda — SCOPE

Composite **serverless compute** module for AWS Lambda. It owns the function
itself plus its directly-attached sub-resources — event source mappings,
resource-based invoke permissions, layer versions, a function URL, and
aliases — so a single module call yields a secure-by-default, invokable
Lambda function wired to upstream execution-role, network, encryption, and
event-source modules.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_lambda_function.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_lambda_function` — keystone
- `aws_lambda_event_source_mapping` — poll-based triggers (SQS, Kinesis, DynamoDB
  Streams, MSK, Amazon MQ, self-managed Kafka, DocumentDB) (`for_each` over a
  caller-keyed map)
- `aws_lambda_permission` — resource-based policy statements granting invoke
  rights to AWS services / accounts / the function URL (`for_each` over a
  caller-keyed map)
- `aws_lambda_layer_version` — shared code/dependency layers owned by this
  module call (`for_each` over a caller-keyed map)
- `aws_lambda_function_url` — optional singleton HTTP(S) invoke endpoint
- `aws_lambda_alias` — named pointers to published versions for traffic
  shifting / blue-green rollout (`for_each` over a caller-keyed map)

## Out-of-scope resources (consumed by reference)

Referenced by `arn`/`id`, never created here:

- **Execution role** — `aws_iam_role` is **not** created here. The caller
  supplies `role` (an execution-role ARN) from `terraform-aws-iam-role`. The
  Terraform identity applying this module needs `iam:PassRole` scoped to that
  role ARN — see **Required IAM permissions** below.
- **Container image** — `aws_ecr_repository` / pushed image are owned by
  `terraform-aws-ecr` (Phase 1). This module only consumes the resulting
  `image_uri` (`<repo_url>:<tag>` or `@<digest>`) when `package_type = "Image"`.
- **Deployment package storage** — an S3 bucket holding a `.zip` artifact is
  owned by `terraform-aws-s3-bucket`; this module consumes `s3_bucket` / `s3_key` /
  `s3_object_version` by reference, or accepts a local `filename` path for
  small zip deployments.
- **VPC networking** — `aws_vpc` / `aws_subnet` / `aws_security_group` are
  owned by `terraform-aws-vpc` and `terraform-aws-security-group`; this module
  consumes `subnet_ids` and `security_group_ids` by reference for
  `vpc_config`.
- **KMS CMK** — `aws_kms_key` is owned by `terraform-aws-kms`; this module
  consumes `kms_key_arn` by reference to encrypt environment variables (and
  optionally the `.zip` deployment package via `source_kms_key_arn`).
- **Event sources** — `aws_sqs_queue` (from `terraform-aws-sqs`, Phase 2),
  `aws_kinesis_stream` (from `terraform-aws-kinesis-stream`, Phase 2),
  `aws_dynamodb_table` streams (from `terraform-aws-dynamodb`), `aws_msk_cluster`
  (from `terraform-aws-msk`, Phase 2), and `aws_mq_broker` (from `terraform-aws-mq`,
  Phase 2) are all owned by sibling modules; this module consumes their
  `stream_arn` / `arn` by reference as `event_source_arn`.
- **DLQ target** — `aws_sqs_queue` or `aws_sns_topic` for `dead_letter_config`
  is owned by `terraform-aws-sqs` / `terraform-aws-sns` (Phase 2); consumed by
  `arn` as `dead_letter_target_arn`.
- **EFS access point** — `aws_efs_access_point` (from `terraform-aws-efs`) is
  consumed by `arn` for `file_system_config`, out of scope here.
- **CloudWatch Log Group** — the function's implicit `/aws/lambda/<name>` log
  group is managed by AWS automatically on first invoke; a caller-managed log
  group with retention/encryption (from `terraform-aws-cloudwatch-log-group`) can
  be wired via `logging_config.log_group` but is not created by this module.
- **Code-signing configuration** — `aws_signer_signing_profile` /
  `aws_lambda_code_signing_config` are out of scope; only `code_signing_config_arn`
  is consumed by reference where a caller enforces signed deployments.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `role` | ARN (string, **required**) | `terraform-aws-iam-role` (execution role) |
| `image_uri` | string (conditionally required) | `terraform-aws-ecr` (container-image deployments) |
| `subnet_ids` | list(string) | `terraform-aws-vpc` |
| `security_group_ids` | list(string) | `terraform-aws-security-group` |
| `kms_key_arn` | ARN | `terraform-aws-kms` (environment variable + zip-package encryption) |
| `source_kms_key_arn` | ARN | `terraform-aws-kms` (optional, zip package only) |
| `dead_letter_target_arn` | ARN | `terraform-aws-sqs` / `terraform-aws-sns` (Phase 2) |
| `event_source_mappings[*].event_source_arn` | ARN | `terraform-aws-sqs`, `terraform-aws-kinesis-stream` (Phase 2), `terraform-aws-dynamodb`, `terraform-aws-msk`, `terraform-aws-mq` (Phase 2) |
| `file_system_config.arn` | ARN | `terraform-aws-efs` (EFS access point) |
| `logging_config.log_group` | Log group name | `terraform-aws-cloudwatch-log-group` |
| `code_signing_config_arn` | ARN | code-signing module/console config (out of scope) |
| `s3_bucket` / `s3_key` / `s3_object_version` | string | `terraform-aws-s3-bucket` (zip deployments) |

## Required IAM permissions

Least-privilege actions the Terraform identity needs:

| Action | Required for |
|---|---|
| `lambda:CreateFunction`, `lambda:GetFunction`, `lambda:UpdateFunctionCode`, `lambda:UpdateFunctionConfiguration`, `lambda:DeleteFunction`, `lambda:GetFunctionConfiguration` | Function lifecycle |
| `lambda:PublishVersion` | `publish = true` versioning |
| `lambda:TagResource`, `lambda:UntagResource`, `lambda:ListTags` | Tagging |
| `lambda:CreateEventSourceMapping`, `lambda:GetEventSourceMapping`, `lambda:UpdateEventSourceMapping`, `lambda:DeleteEventSourceMapping` | Event source mappings |
| `lambda:AddPermission`, `lambda:GetPolicy`, `lambda:RemovePermission` | Resource-based invoke permissions |
| `lambda:PublishLayerVersion`, `lambda:GetLayerVersion`, `lambda:DeleteLayerVersion` | Layer versions |
| `lambda:CreateFunctionUrlConfig`, `lambda:GetFunctionUrlConfig`, `lambda:UpdateFunctionUrlConfig`, `lambda:DeleteFunctionUrlConfig` | Function URL |
| `lambda:CreateAlias`, `lambda:GetAlias`, `lambda:UpdateAlias`, `lambda:DeleteAlias` | Aliases |
| **`iam:PassRole`** (scoped to the specific execution-role ARN passed as `role`) | **Mandatory on every apply.** Lambda's `CreateFunction`/`UpdateFunctionConfiguration` APIs require the caller to pass the execution role to the Lambda service; without this the very first `terraform apply` fails with `AccessDenied` on `iam:PassRole`, not on any `lambda:*` action. Scope the condition to `iam:PassedToService = lambda.amazonaws.com` and the exact role ARN — never a wildcard. |
| `kms:DescribeKey`, `kms:CreateGrant` | Only when `kms_key_arn` / `source_kms_key_arn` is a customer-managed key — the CMK's key policy must independently allow the Lambda execution role (not just the Terraform identity) to `kms:Decrypt` |
| `ec2:CreateNetworkInterface`, `ec2:DescribeNetworkInterfaces`, `ec2:DeleteNetworkInterface` | Only relevant to the Lambda **service** (via the execution role), not the Terraform identity — called out here because it is the #1 destroy-ordering gotcha for VPC-attached functions |
| `ecr:GetDownloadUrlForLayer`, `ecr:BatchGetImage`, `ecr:GetRepositoryPolicy` | Only relevant to the Lambda service resolving `image_uri` at invoke time (via the execution role / ECR repository policy), not the Terraform identity |

## AWS Prerequisites

- **No module-created service-linked role.** Lambda does not require a
  service-linked role for standard function creation. VPC-attached functions
  rely on the AWS-managed ENI management on Lambda's side (Hyperplane ENIs since
  2019), which requires no caller action but is still subject to the
  documented ENI-cleanup latency on destroy (see Provider gotchas).
- **Execution role trust policy is a prerequisite, not created here.** The
  role supplied via `role` must have a trust policy allowing
  `lambda.amazonaws.com` to `sts:AssumeRole`; that trust relationship is owned
  by `terraform-aws-iam-role`, not validated by this module.
- **Container images (`package_type = "Image"`, this module's default)** — the
  ECR repository must already contain a pushed image tagged/digested at
  `image_uri`; Lambda validates the image manifest and entrypoint at function
  create/update time. The ECR repository policy must grant the Lambda service
  (or the specific function/account) pull access, or invocation fails.
- **Reserved concurrent executions draw from the account's regional pool**
  (default 1,000 concurrent executions per Region, adjustable via Service
  Quotas). Setting `reserved_concurrent_executions` on this function reduces
  the shared "unreserved" pool available to every other function in the
  account/Region — coordinate before setting a large reservation.
- **Function URLs are a public network surface if misconfigured.** Even with
  `authorization_type = "AWS_IAM"`, the URL is internet-reachable; IAM auth
  only gates *who* can invoke it, not network exposure. There is no way to
  restrict a function URL to a VPC — use API Gateway + VPC Link if
  network-level isolation is required in addition to IAM auth.
- **Lambda Layers count against the 250 MB unzipped deployment package limit**
  (function code + up to 5 layers combined) and the account's per-Region
  layer-version storage quota (75 GB total, soft).
- **Event source mappings against SQS/Kinesis/DynamoDB Streams require the
  execution role** (not the Terraform identity) to hold
  `sqs:ReceiveMessage`/`sqs:DeleteMessage`/`sqs:GetQueueAttributes` or the
  stream-read equivalents — granted via `terraform-aws-iam-role` /
  `terraform-aws-iam-policy`, out of scope here.
- **us-east-1:** no global-resource constraint applies to Lambda itself.
  (Lambda@Edge — a distinct invocation model consumed by CloudFront — does
  require `us-east-1` publishing, but Lambda@Edge is explicitly out of scope
  for this module; see Design decisions.)

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Function name (Lambda's `id` is `function_name`) | Reference lookups, `aws_lambda_permission.function_name` in sibling stacks |
| `arn` | Unqualified function ARN (`arn:aws:lambda:<region>:<account>:function:<name>`) — cross-resource reference type | `terraform-aws-iam-policy` (resource ARNs), EventBridge/S3/SNS trigger configuration in sibling modules |
| `function_name` | Function name | `aws_lambda_permission`, `aws_lambda_event_source_mapping`, CLI/SDK invokes |
| `invoke_arn` | API Gateway integration URI ARN | `terraform-aws-apigateway` (future), REST/HTTP API integrations |
| `qualified_arn` | Version-qualified ARN (when `publish = true`) | Alias targets, strict version pinning in downstream integrations |
| `version` | Latest published version number | `aws_lambda_alias.function_version`, blue/green tooling |
| `invoke_mode` / `function_url` | Function URL endpoint (when enabled) | API consumers, DNS/CNAME wiring |
| `layer_arns` | Map of created layer version ARNs | Other Lambda functions consuming shared layers |
| `alias_arns` | Map of created alias ARNs | `aws_lambda_permission.qualifier`, event source mapping targets |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

## Provider gotchas

- **`package_type` mutual exclusivity is enforced two different ways, not one
  clean discriminated union.** `filename`, `image_uri`, and `s3_bucket` are
  mutually `ConflictsWith` at the schema level ("one of `filename`,
  `image_uri`, or `s3_bucket` must be specified"), but `handler` and `runtime`
  are only documented as "Required if `package_type` is `Zip`" — the provider
  does **not** hard-fail at plan time if they are omitted for a Zip function;
  the AWS API itself rejects the `CreateFunction` call at apply time. This
  module encodes the pairing as an explicit `validation {}` block on
  `package_type`/`handler`/`runtime`/`image_uri` so the failure surfaces at
  `terraform plan`, not mid-apply against the live API.
- **`image_config` is only valid with `package_type = "Image"`**; setting it
  alongside a Zip package is silently ignored by some provider versions and
  rejected by others — gated behind the same validation.
- **VPC-attached functions have slow, asymmetric destroy timing.** Since the
  2019 Hyperplane ENI redesign, ENI cleanup after a VPC-attached function is
  destroyed can lag by several minutes; a dependent security-group or subnet
  destroy immediately after can fail with "has a dependent object" until the
  ENI is reclaimed. `replace_security_groups_on_destroy` +
  `replacement_security_group_ids` exist specifically to unblock this by
  swapping the function onto a disposable SG before deletion.
- **`kms_key_arn` behavior is asymmetric.** If omitted while `environment`
  variables are set, AWS uses its own service-managed key (no CMK). If
  supplied while no environment variables are set, the API **silently drops**
  the key configuration — Terraform will show perpetual drift if a CMK is
  wired to a function with an empty `environment` block. This module documents
  the coupling and only renders `kms_key_arn` when `environment_variables` is
  non-empty.
- **`filter_criteria` / `destination_config` on event source mappings are
  source-type-gated,** not universally available (e.g. `destination_config`
  for on-failure records is stream/Kafka-only, not valid for plain SQS).
- **`aws_lambda_permission` with `function_url_auth_type` is a distinct grant
  from a normal `lambda:InvokeFunction` permission** — a function URL with
  `authorization_type = "AWS_IAM"` still needs an explicit
  `aws_lambda_permission` (action `lambda:InvokeFunctionUrl`) per allowed
  principal; it is not implied by the function URL resource itself.
- **`aws_lambda_function_url` with `authorization_type = "NONE"` has
  irreversible drift on destroy** — AWS auto-adds `lambda:InvokeFunctionUrl`
  (public) and `lambda:InvokeFunction` (`InvokedViaFunctionUrl=true`)
  permissions on creation that are **not removed** when the URL resource is
  destroyed, per the provider's own documented note. This module defaults
  `authorization_type` away from `"NONE"` specifically to avoid ever creating
  that dangling public grant.
- **`aws_lambda_layer_version` is immutable per version** — any change to
  `filename`/`s3_key`/`compatible_runtimes`/etc. force-replaces (publishes a
  new version) unless `skip_destroy = true`, in which case old versions become
  Terraform-orphaned (billed, undeleted) by design. Document this cost
  tradeoff wherever `skip_destroy` is exposed.
- **`aws_lambda_alias.function_version` is NOT computed from `publish`
  automatically** — callers must explicitly reference
  `aws_lambda_function.this.version` (or a fixed version string); pointing an
  alias at `"$LATEST"` in production defeats the purpose of aliasing for
  controlled rollout.
- **`tags` vs `tags_all`.** In the v6 provider schema only `aws_lambda_function`
  and `aws_lambda_event_source_mapping` expose a `tags` argument, so `var.tags`
  flows to exactly those two (per-mapping `tags` merge on top); `tags_all` is
  the computed merge of resource tags over provider `default_tags` (resource
  tags win). `aws_lambda_permission`, `aws_lambda_layer_version`,
  `aws_lambda_function_url`, and `aws_lambda_alias` carry **no** `tags`/`tags_all`
  attribute — the module deliberately does not attempt to tag them (verified
  against `hashicorp/aws` v6.53 schema).
- **`reserved_concurrent_executions = 0` disables the function entirely**
  (no invocations succeed) while `-1` (the provider default) means
  unreserved/unlimited within the account pool — these are easy to confuse in
  review; `0` is a valid "kill switch" value, not an error.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Deployment type | `package_type = "Image"` (container image from a scanned, immutable ECR digest) | `package_type = "Zip"` with `runtime`/`handler`/`filename` or `s3_bucket`/`s3_key` |
| Environment variable encryption | Customer-managed `kms_key_arn` used when supplied; falls back to the AWS-managed Lambda service key when `kms_key_arn` is null (never plaintext-only — Lambda always encrypts environment variables at rest) | Supply `kms_key_arn = null` to accept the AWS-managed key (still encrypted, just not customer-controlled) |
| Function URL | **Not created** unless `create_function_url = true` | `create_function_url = true` |
| Function URL auth | `authorization_type = "AWS_IAM"` when a function URL is created — `"NONE"` (public, unauthenticated) is **not reachable as a default** and requires an explicit, documented override | Set `function_url_authorization_type = "NONE"` (secure-by-default opt-out — requires a documented exception per FCA/GLBA posture) |
| VPC placement | Supported via `vpc_config` (`subnet_ids` + `security_group_ids`); **not enforced** because many Lambda use cases (event processing with no private resource access) are more secure with no ENIs at all | Omit `vpc_config` for a non-VPC function; supply it to place the function in `terraform-aws-vpc` private subnets |
| Dead-letter queue | Wired automatically (`dead_letter_config`) whenever `dead_letter_target_arn` is supplied — **no separate enable flag**, presence of the ARN is the switch | Leave `dead_letter_target_arn = null` to run without a DLQ (async invocation failures are then only visible via `aws_lambda_function_event_invoke_config`, out of scope here, or CloudWatch metrics) |
| Reserved concurrency | `reserved_concurrent_executions = null` (provider default `-1`, unreserved) — **not** hardened to a low number by default, since an overly low reservation can itself be a self-inflicted denial-of-service | Set `reserved_concurrent_executions` explicitly to cap blast radius on a specific function, or `0` to hard-disable |
| Tracing | Not forced to `Active` by default (X-Ray costs money per trace and is a workload-level decision) — exposed via `tracing_config` | Set `tracing_config = { mode = "Active" }` for production observability |
| Code signing | Not enforced by default; `code_signing_config_arn` is accepted when the caller has a signing pipeline | Wire `code_signing_config_arn` to require signed deployment packages |
| Ephemeral storage | Provider default (512 MB) unless overridden | `ephemeral_storage.size` up to 10,240 MB |
| Snap Start | Off by default (`snap_start = null`); opt-in per the runtime's SnapStart support (currently Java, and to a lesser extent Python/.NET) | Set `snap_start = { apply_on = "PublishedVersions" }` |

## Design decisions

- **`package_type = "Image"` is the module default**, per the Casey's Phase 7
  design note. Container images pin an immutable digest, integrate with the
  same ECR vulnerability-scanning and lifecycle-policy controls already
  required for `terraform-aws-ecr`, and avoid the "mystery zip on a build agent"
  provenance gap that Zip deployments are prone to in a regulated environment.
  Zip-based deployment (`package_type = "Zip"`) remains a fully supported,
  first-class alternative for small/simple functions where a container build
  pipeline is disproportionate overhead — it is not deprecated, just not the
  default.
- **The execution role is a required input, never created here.** Baking IAM
  role creation into every service module would fragment least-privilege
  policy ownership across dozens of modules; `terraform-aws-iam-role` is the
  single place execution-role trust policies and permission policies are
  authored and reviewed. This module's job is to consume that role's `arn`
  and correctly `iam:PassRole` it — the single most common Lambda-via-Terraform
  failure mode when omitted from the calling identity's policy.
- **Event source mappings, permissions, layers, and aliases are all
  `for_each` child collections keyed by caller-supplied stable strings** (not
  `count`), consistent with every other composite in this library — this
  lets a caller add/remove one SQS trigger or one alias without perturbing
  the index-based identity of the others.
- **Function URL is modeled as a conditional singleton** (`for_each` over a
  0-or-1 map) rather than a plain boolean-gated resource block, keeping the
  "optional single resource" pattern consistent with how `terraform-aws-vpc`
  models its single conditional Internet Gateway.
- **DLQ target is consumed by ARN only** (SQS or SNS) — this module does not
  create the dead-letter queue/topic itself, keeping ownership of retention,
  encryption, and alerting on the DLQ with the sibling storage/messaging
  module that created it.
- **Lambda@Edge is explicitly out of scope.** Lambda@Edge functions are a
  distinct CloudFront-associated invocation model with their own `us-east-1`
  publishing constraint, restricted runtime/feature set, and a different
  IAM trust principal (`edgelambda.amazonaws.com` in addition to
  `lambda.amazonaws.com`). Treating it as a mode of this module would leak
  CloudFront's `us-east-1` global-resource constraint into every Lambda call
  site; it is deferred to `terraform-aws-cloudfront`'s design if/when needed.
