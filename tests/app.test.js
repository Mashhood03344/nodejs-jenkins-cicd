const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");
const app = require("../src/app");

let server;
let baseUrl;

before(async () => {
    await new Promise((resolve, reject) => {
        server = app.listen(0, "127.0.0.1", resolve);
        server.once("error", reject);
    });

    baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
    if (!server) return;

    await new Promise((resolve, reject) => {
        server.close((error) => {
            if (error) reject(error);
            else resolve();
        });
    });
});

test("Homepage returns HTTP 200", async () => {
    const response = await fetch(`${baseUrl}/`);

    assert.equal(response.status, 200);

    const body = await response.text();

    assert.match(
    body,
    /Secure Cloud-Native Application Delivery/
    );

    assert.match(
    body,
    /Release 2\.0 - Jenkins Automated Deployment/
    );
});

test("Liveness endpoint returns healthy", async () => {
    const response = await fetch(`${baseUrl}/health`);

    assert.equal(response.status, 200);

    assert.deepEqual(await response.json(), {
        status: "healthy"
    });
});

test("Readiness endpoint returns ready", async () => {
    const response = await fetch(`${baseUrl}/ready`);

    assert.equal(response.status, 200);

    assert.deepEqual(await response.json(), {
        status: "ready"
    });
});

test("Application information is correct", async () => {
    const response = await fetch(`${baseUrl}/api/info`);

    assert.equal(response.status, 200);

    assert.deepEqual(await response.json(), {
        application: "nodejs-demo-app",
        version: process.env.APP_VERSION || "1.0.0"
    });
});

test("Unknown endpoint returns HTTP 404", async () => {
    const response = await fetch(`${baseUrl}/invalid`);

    assert.equal(response.status, 404);

    assert.deepEqual(await response.json(), {
        error: "Resource not found"
    });
});

test("Framework information is not disclosed", async () => {
    const response = await fetch(`${baseUrl}/health`);

    assert.equal(response.headers.has("x-powered-by"), false);

    await response.json();
});

test("API returns JSON content type", async () => {
    const response = await fetch(`${baseUrl}/api/info`);

    assert.match(
        response.headers.get("content-type") || "",
        /^application\/json\b/
    );

    await response.json();
});
