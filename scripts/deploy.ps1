# Usage: .\scripts\deploy.ps1 -Color green -Image nginx:1.28-alpine
param(
    [Parameter(Mandatory = $true)][ValidateSet("blue", "green")][string]$Color,
    [Parameter(Mandatory = $true)][string]$Image
)

$env:AWS_PAGER = ""

# Only allow official nginx tags (blocks typos and shell injection)
if ($Image -notmatch '^nginx:[A-Za-z0-9._-]+$') {
    throw "Image must look like nginx:1.28-alpine"
}

# Find the server's ID from Terraform outputs (nothing hardcoded)
$tfDir = Join-Path $PSScriptRoot "..\terraform"
$instanceId = (terraform "-chdir=$tfDir" output -raw "${Color}_instance_id").Trim()
if (-not $instanceId) { throw "Could not read ${Color}_instance_id from Terraform" }
Write-Host "Deploying $Image to $Color ($instanceId)..."

# Linux commands the server will run
$cmds = @(
    "set -e",
    "docker pull -q $Image > /dev/null",
    "docker rm -f web || true",
    "docker run -d --name web --restart unless-stopped -p 3000:80 $Image",
    "sleep 3",
    "curl -sI http://127.0.0.1:3000 | grep -i -E '^(HTTP|server)'"
)

# A JSON file avoids PowerShell quoting problems (forward slashes for the AWS CLI)
$tmp = (Join-Path $env:TEMP "ssm-params.json") -replace '\\', '/'
@{ commands = $cmds } | ConvertTo-Json -Compress | Set-Content -Path $tmp -Encoding ascii

$cmdId = aws ssm send-command --instance-ids $instanceId --document-name "AWS-RunShellScript" --parameters "file://$tmp" --query "Command.CommandId" --output text
if (-not $cmdId) { throw "send-command returned no command ID" }
Write-Host "SSM command ID: $cmdId"

# Wait until SSM finishes
do {
    Start-Sleep -Seconds 5
    $status = aws ssm get-command-invocation --command-id $cmdId --instance-id $instanceId --query "Status" --output text
} while ($status -in @("Pending", "InProgress", "Delayed"))

aws ssm get-command-invocation --command-id $cmdId --instance-id $instanceId --query "StandardOutputContent" --output text

if ($status -eq "Success") {
    Write-Host "SUCCESS: $Color runs $Image" -ForegroundColor Green
} else {
    Write-Host "FAILED ($status). Server error output:" -ForegroundColor Red
    aws ssm get-command-invocation --command-id $cmdId --instance-id $instanceId --query "StandardErrorContent" --output text
    exit 1
}