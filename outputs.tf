###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = "The Lambda function id (which is the function name)."
 value = aws_lambda_function.this.id
}

output "arn" {
 description = <<EOT
Unqualified ARN of the Lambda function (cross-resource reference type:
arn:aws:lambda:<region>:<account>:function:<name>). Referenced by IAM policies,
EventBridge/S3/SNS trigger targets, and event source mappings.
EOT
 value = aws_lambda_function.this.arn
}

###############################################################################
# Function attributes
###############################################################################

output "function_name" {
 description = "The function name. Consumed by aws_lambda_permission, aws_lambda_event_source_mapping, and CLI/SDK invokes."
 value = aws_lambda_function.this.function_name
}

output "invoke_arn" {
 description = "ARN used to invoke the function from API Gateway integrations (integration URI)."
 value = aws_lambda_function.this.invoke_arn
}

output "qualified_arn" {
 description = "Version-qualified function ARN (…:function:<name>:<version>). Meaningful when publish = true; use as an alias target or for strict version pinning."
 value = aws_lambda_function.this.qualified_arn
}

output "qualified_invoke_arn" {
 description = "Version-qualified invoke ARN for API Gateway integrations."
 value = aws_lambda_function.this.qualified_invoke_arn
}

output "version" {
 description = "Latest published version of the function ($LATEST unless publish = true). Consumed by aws_lambda_alias.function_version and blue/green tooling."
 value = aws_lambda_function.this.version
}

output "last_modified" {
 description = "Timestamp of the last function modification."
 value = aws_lambda_function.this.last_modified
}

output "source_code_size" {
 description = "Size (bytes) of the function deployment package."
 value = aws_lambda_function.this.source_code_size
}

output "signing_job_arn" {
 description = "ARN of the signing job (present only when code signing is enforced)."
 value = aws_lambda_function.this.signing_job_arn
}

###############################################################################
# Function URL (conditionally present — null when create_function_url = false)
###############################################################################

output "function_url" {
 description = "HTTPS endpoint of the function URL when created; null otherwise. Internet-reachable — auth is governed by function_url_authorization_type."
 value = try(aws_lambda_function_url.this["this"].function_url, null)
}

output "function_url_id" {
 description = "The generated id (subdomain) of the function URL when created; null otherwise."
 value = try(aws_lambda_function_url.this["this"].url_id, null)
}

output "function_url_invoke_mode" {
 description = "Invoke mode of the function URL when created (BUFFERED or RESPONSE_STREAM); null otherwise."
 value = try(aws_lambda_function_url.this["this"].invoke_mode, null)
}

###############################################################################
# Child collections (maps keyed by the caller's stable key)
###############################################################################

output "event_source_mapping_uuids" {
 description = "Map of event-source-mapping key => UUID. Consumed for targeted enable/disable and imports."
 value = { for k, m in aws_lambda_event_source_mapping.this: k => m.uuid }
}

output "event_source_mapping_arns" {
 description = "Map of event-source-mapping key => ARN."
 value = { for k, m in aws_lambda_event_source_mapping.this: k => m.arn }
}

output "permission_statement_ids" {
 description = "Map of permission key => statement id of each resource-based invoke grant."
 value = { for k, p in aws_lambda_permission.this: k => p.statement_id }
}

output "layer_version_arns" {
 description = "Map of layer key => versioned layer ARN (…:layer:<name>:<version>). Attach these to functions via var.layers."
 value = { for k, l in aws_lambda_layer_version.this: k => l.arn }
}

output "layer_version_layer_arns" {
 description = "Map of layer key => unversioned layer ARN (…:layer:<name>)."
 value = { for k, l in aws_lambda_layer_version.this: k => l.layer_arn }
}

output "layer_version_versions" {
 description = "Map of layer key => published version number."
 value = { for k, l in aws_lambda_layer_version.this: k => l.version }
}

output "alias_arns" {
 description = "Map of alias key => alias ARN (…:function:<name>:<alias>)."
 value = { for k, a in aws_lambda_alias.this: k => a.arn }
}

output "alias_invoke_arns" {
 description = "Map of alias key => alias invoke ARN for API Gateway integrations."
 value = { for k, a in aws_lambda_alias.this: k => a.invoke_arn }
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the Lambda function, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_lambda_function.this.tags_all
}
