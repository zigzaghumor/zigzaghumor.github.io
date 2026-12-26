param(
    [switch]$Fetch
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$rubyScript = Join-Path $PSScriptRoot 'check-upstream-compat.rb'

if (Get-Command ruby -ErrorAction SilentlyContinue) {
    if ($Fetch) {
        & ruby $rubyScript --fetch
    } else {
        & ruby $rubyScript
    }
    exit $LASTEXITCODE
}

throw "Ruby is required to run $rubyScript"
