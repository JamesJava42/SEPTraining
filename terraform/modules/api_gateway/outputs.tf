output "api_id" { value = aws_apigatewayv2_api.this.id }
output "invoke_url" { value = aws_apigatewayv2_stage.default.invoke_url }
output "stage_name" { value = aws_apigatewayv2_stage.default.name }
output "vpc_link_id" { value = aws_apigatewayv2_vpc_link.this.id }
