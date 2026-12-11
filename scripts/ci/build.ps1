$ErrorActionPreference = "Stop"

function Assert-Exit {
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code $LASTEXITCODE"
    }
}

$workspace = (Get-Location).Path
$image = "$($env:IMAGE_NAME):$($env:GIT_COMMIT)"

# Run application tests without installing Node.js locally
docker run --rm `
    --mount "type=bind,source=$workspace,target=/source,readonly" `
    node:24-alpine `
    sh -ec "mkdir /app; cp -R /source/src /source/tests /source/package*.json /app/; cd /app; npm ci; npm test; npm audit --omit=dev --audit-level=high"

Assert-Exit

# Build the application image
docker build `
    --platform linux/amd64 `
    --build-arg "APP_VERSION=$env:GIT_COMMIT" `
    --label "org.opencontainers.image.revision=$env:GIT_COMMIT" `
    --label "org.opencontainers.image.source=https://github.com/Mashhood03344/nodejs-jenkins-cicd" `
    --tag $image .

Assert-Exit

Write-Host "Successfully built $image"