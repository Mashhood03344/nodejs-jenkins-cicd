$ErrorActionPreference = "Stop"

$image = "$($env:IMAGE_NAME):$($env:GIT_COMMIT)"
$name = "jenkins-smoke-$env:BUILD_NUMBER"
$started = $false

try {
    docker run -d `
        --name $name `
        --read-only `
        --cap-drop ALL `
        --security-opt no-new-privileges:true `
        --memory 128m `
        --memory-swap 128m `
        --cpus 0.2 `
        --pids-limit 128 `
        -p 127.0.0.1::3000 `
        $image

    if ($LASTEXITCODE -ne 0) {
        throw "Container startup failed"
    }

    $started = $true

    $binding = docker port $name 3000/tcp
    if ($LASTEXITCODE -ne 0) {
        throw "Cannot retrieve published port"
    }

    $port = ($binding | Select-Object -First 1).Split(":")[-1]
    $baseUrl = "http://127.0.0.1:$port"

    $ready = $false

    for ($i = 0; $i -lt 30; $i++) {
        try {
            $response = Invoke-RestMethod `
                "$baseUrl/ready" -TimeoutSec 2

            if ($response.status -eq "ready") {
                $ready = $true
                break
            }
        }
        catch {
            Start-Sleep -Seconds 1
        }
    }

    if (-not $ready) {
        throw "Application readiness verification failed"
    }

    $health = Invoke-RestMethod "$baseUrl/health"
    $info = Invoke-RestMethod "$baseUrl/api/info"

    if ($health.status -ne "healthy") {
        throw "Health verification failed"
    }

    if ($info.version -ne $env:GIT_COMMIT) {
        throw "Application version mismatch"
    }

    if ($info.application -ne "nodejs-demo-app") {
        throw "Application identity mismatch"
    }

    $uid = docker exec $name id -u

    if ($LASTEXITCODE -ne 0 -or $uid.Trim() -ne "1000") {
        throw "Non-root execution verification failed"
    }

    docker stop --time 15 $name

    if ($LASTEXITCODE -ne 0) {
        throw "Graceful shutdown failed"
    }

    $exitCode = docker inspect `
        --format '{{.State.ExitCode}}' $name

    if ($LASTEXITCODE -ne 0 -or $exitCode.Trim() -ne "0") {
        throw "Unexpected container exit code"
    }

    $logs = docker logs $name 2>&1 | Out-String

    if ($logs -notmatch '"event"\s*:\s*"shutdown_initiated"') {
        throw "Graceful shutdown event missing"
    }

    Write-Host "All container runtime checks passed"
}
finally {
    if ($started) {
        docker logs $name 2>&1 | Out-Host
        docker rm -f $name | Out-Host
    }
}