$ErrorActionPreference = "Stop"

$workspace = (Get-Location).Path
$image = "$($env:IMAGE_NAME):$($env:GIT_COMMIT)"
$archive = Join-Path $workspace "image.tar"

try {
    docker save --output $archive $image

    if ($LASTEXITCODE -ne 0) {
        throw "Image export failed"
    }

    docker run --rm `
        --mount "type=bind,source=$workspace,target=/work,readonly" `
        --mount "type=volume,source=jenkins-trivy-cache,target=/root/.cache/" `
        aquasec/trivy:0.69.3 `
        image `
        --timeout 15m `
        --input /work/image.tar `
        --severity HIGH,CRITICAL `
        --exit-code 1 `
        --format table

    if ($LASTEXITCODE -ne 0) {
        throw "Container vulnerability scanning failed"
    }
}
finally {
    Remove-Item $archive -Force -ErrorAction SilentlyContinue
}