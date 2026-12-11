$ErrorActionPreference = "Stop"

$image = "$($env:IMAGE_NAME):$($env:GIT_COMMIT)"

$oldConfig = $env:DOCKER_CONFIG
$oldHost = $env:DOCKER_HOST
$oldContext = $env:DOCKER_CONTEXT

$dockerHost = docker context inspect `
    --format '{{.Endpoints.docker.Host}}'

if ($LASTEXITCODE -ne 0 -or -not $dockerHost) {
    throw "Cannot identify Docker endpoint"
}

if ([string]::IsNullOrWhiteSpace($env:DOCKERHUB_USERNAME)) {
    throw "Docker Hub username is missing"
}

if ([string]::IsNullOrWhiteSpace($env:DOCKERHUB_TOKEN)) {
    throw "Docker Hub token is missing"
}

$config = Join-Path $env:TEMP (
    "jenkins-docker-" + [guid]::NewGuid()
)

New-Item -ItemType Directory -Path $config | Out-Null

try {
    $env:DOCKER_CONFIG = $config
    $env:DOCKER_HOST = $dockerHost.Trim()

    Remove-Item Env:DOCKER_CONTEXT `
        -ErrorAction SilentlyContinue

    $pair = $env:DOCKERHUB_USERNAME + ":" +
        $env:DOCKERHUB_TOKEN

    $encoded = [Convert]::ToBase64String(
        [Text.Encoding]::UTF8.GetBytes($pair)
    )

    $authConfig = @{
        auths = @{
            "https://index.docker.io/v1/" = @{
                auth = $encoded
            }
        }
    }

    $authConfig |
        ConvertTo-Json -Depth 5 |
        Set-Content "$config/config.json" -Encoding ASCII

    Write-Host "Publishing application image"

    docker push $image

    if ($LASTEXITCODE -ne 0) {
        throw "Image publishing failed"
    }

    $refs = docker image inspect `
        --format '{{json .RepoDigests}}' $image

    if ($LASTEXITCODE -ne 0 -or -not $refs) {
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
    $env:DOCKER_CONFIG = $oldConfig
    $env:DOCKER_HOST = $oldHost
    $env:DOCKER_CONTEXT = $oldContext

    Remove-Item $config -Recurse -Force
}