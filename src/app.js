const express = require("express");

const app = express();

const PORT = process.env.PORT || 3000;
const VERSION = process.env.APP_VERSION || "1.0.0";

let isReady = true;

app.disable("x-powered-by");

app.get("/", (req, res) => {
    res.status(200).send(`
        <!DOCTYPE html>
        <html lang="en">
            <head>
                <meta charset="UTF-8">
                <title>Node.js CI/CD Platform</title>
            </head>
            <body style="font-family: Arial;
                         text-align: center;
                         padding: 60px;">
                <h1>Node.js CI/CD Platform</h1>
                <p>Secure Cloud-Native Application Delivery</p>
                <p>Release 2.0 - GitOps Automated Deployment</p>
                <p>GitHub Actions | Docker | Kubernetes | Argo CD</p>
                <a href="/health">Health Status</a>
            </body>
        </html>
    `);
});

app.get("/health", (req, res) => {
    res.status(200).json({
        status: "healthy"
    });
});

app.get("/ready", (req, res) => {
    res.status(isReady ? 200 : 503).json({
        status: isReady ? "ready" : "not ready"
    });
});

app.get("/api/info", (req, res) => {
    res.status(200).json({
        application: "nodejs-demo-app",
        version: VERSION
    });
});

app.use((req, res) => {
    res.status(404).json({
        error: "Resource not found"
    });
});

if (require.main === module) {
    const server = app.listen(PORT, "0.0.0.0", () => {
        console.log(JSON.stringify({
            level: "info",
            event: "application_started",
            port: PORT,
            version: VERSION,
            timestamp: new Date().toISOString()
        }));
    });

    function shutdown(signal) {
        if (!isReady) return;

        isReady = false;

        console.log(JSON.stringify({
            level: "info",
            event: "shutdown_initiated",
            signal,
            timestamp: new Date().toISOString()
        }));

        const timeout = setTimeout(() => {
            process.exit(1);
        }, 10000);

        timeout.unref();

        server.close((error) => {
            clearTimeout(timeout);
            process.exit(error ? 1 : 0);
        });
    }

    process.on("SIGTERM", () => shutdown("SIGTERM"));
    process.on("SIGINT", () => shutdown("SIGINT"));
}

module.exports = app;