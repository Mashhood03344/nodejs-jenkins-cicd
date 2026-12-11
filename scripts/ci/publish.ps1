$ErrorActionPreference = "Stop"

$image = "$($env:IMAGE_NAME):$($env:GIT_COMMIT)"
$oldConfig = $env:DOCKER_CONFIG
$oldHost = $env:DOCKER_HOST
$oldContext = $env:DOCKER_CONTEXT

$dockerHost = docker context inspect `
    --format '{{.Endpoints.docker.Host}}'

if ($LASTEXITCODE -ne 0) {
    throw "Cannot identify Docker endpoint"
}

$config = Join-Path $env:TEMP (
    "jenkins-docker-" + [guid]::NewGuid()
)

New-Item -ItemType Directory -Path $config | Out-Null

try {
    $env:DOCKER_CONFIG = $config
    $env:DOCKER_HOST = $dockerHost.Trim()
    Remove-Item Env:DOCKER_CONTEXT -ErrorAction SilentlyContinue

    '{"auths":{"https://index.docker.io/v1/":{}}}' |
        Set-Content "$config/config.json" -Encoding ASCII

    $env:DOCKERHUB_TOKEN |
        docker login `
            --username $env:DOCKERHUB_USERNAME `
            --password-stdin

    if ($LASTEXITCODE -ne 0) {
        throw "Docker Hub authentication failed"
    }

    docker push $image

    if ($LASTEXITCODE -ne 0) {
        throw "Image publishing failed"
    }

    $refs = docker image inspect `
        --format '{{json .RepoDigests}}' $image

    if ($LASTEXITCODE -ne 0) {
        throw "Image inspection failed"
    }

    $pattern = '^' + [regex]::Escape($env:IMAGE_NAME) +
        '@sha256:[a-f0-9]{64}$'

    $reference = @(
        ($refs | ConvertFrom-Json) |
        Where-Object { $_ -match $pattern }
    )

    if ($reference.Count -ne 1) {
        throw "Valid registry digest not found"
    }

    docker buildx imagetools inspect $reference[0]

    if ($LASTEXITCODE -ne 0) {
        throw "Registry digest verification failed"
    }

    Set-Content -Path image-reference.txt `
        -Value $reference[0] -Encoding ASCII

    Write-Host "Published immutable image: $($reference[0])"
}
finally {
    docker logout | Out-Host

    $env:DOCKER_CONFIG = $oldConfig
    $env:DOCKER_HOST = $oldHost
    $env:DOCKER_CONTEXT = $oldContext

    Remove-Item $config -Recurse -Force
}