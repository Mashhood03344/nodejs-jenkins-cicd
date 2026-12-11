$ErrorActionPreference = "Stop"

$workspace = (Get-Location).Path
$reference = (Get-Content image-reference.txt -Raw).Trim()

$pattern = '^' + [regex]::Escape($env:IMAGE_NAME) +
    '@sha256:[a-f0-9]{64}$'

if ($reference -notmatch $pattern) {
    throw "Invalid immutable image reference"
}

$digest = $reference.Split("@")[1]

$file = "deploy/overlays/production/kustomization.yaml"

$content = Get-Content $file -Raw

if ($content -notmatch 'newTag:\s*PLACEHOLDER') {
    throw "Expected image placeholder missing"
}

$content = $content -replace `
    'newTag:\s*PLACEHOLDER', "digest: $digest"

[System.IO.File]::WriteAllText(
    (Join-Path $workspace $file),
    $content,
    [System.Text.UTF8Encoding]::new($false)
)

New-Item -ItemType Directory -Force rendered | Out-Null

$yaml = docker run --rm `
    --mount "type=bind,source=$workspace,target=/work,readonly" `
    registry.k8s.io/kubectl:v1.30.14 `
    kustomize /work/deploy/overlays/production

if ($LASTEXITCODE -ne 0 -or -not $yaml) {
    throw "Kustomize rendering failed"
}

[System.IO.File]::WriteAllLines(
    (Join-Path $workspace "rendered/production.yaml"),
    [string[]]$yaml,
    [System.Text.UTF8Encoding]::new($false)
)

$rendered = Get-Content rendered/production.yaml -Raw

if (
    $rendered -notmatch [regex]::Escape("image: $reference") `
    -or $rendered -match "PLACEHOLDER"
) {
    throw "Rendered image validation failed"
}

docker run --rm `
    --mount "type=bind,source=$workspace,target=/work,readonly" `
    ghcr.io/yannh/kubeconform:v0.7.0 `
    -strict `
    -summary `
    -kubernetes-version 1.30.14 `
    /work/rendered/production.yaml

if ($LASTEXITCODE -ne 0) {
    throw "Kubernetes schema validation failed"
}

docker run --rm `
    --mount "type=bind,source=$workspace,target=/work,readonly" `
    --mount "type=volume,source=jenkins-trivy-cache,target=/root/.cache/" `
    aquasec/trivy:0.69.3 `
    config `
    --severity HIGH,CRITICAL `
    --exit-code 1 `
    /work/rendered

if ($LASTEXITCODE -ne 0) {
    throw "Kubernetes security validation failed"
}

Write-Host "Manifest validation successful"