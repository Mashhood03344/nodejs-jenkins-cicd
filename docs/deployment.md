# Deployment and operating procedures

## Prerequisites

Existing Kubernetes cluster and kubectl access on the administration host, Longhorn storage class, GitHub repository, Docker Hub repository and write-capable personal access token, Jenkins-compatible Java on the external Windows agent, Docker Desktop running Linux containers, and SSH key access. Public registry image pulls do not require an image pull secret. Local Node.js installation is not required. Confirm Kubernetes version, available storage, worker labels, node capacity, registry repository and credential IDs before deploying.

## Administrator bootstrap (one-time)

From the approved repository on the control-plane host:

```bash
git clone --branch main --single-branch https://github.com/Mashhood03344/nodejs-jenkins-cicd.git
cd nodejs-jenkins-cicd
kubectl config current-context
kubectl get nodes -L node-role.kubernetes.io/worker
kubectl top nodes
kubectl get storageclass
kubectl get namespaces
kubectl get pvc -A
kubectl apply --dry-run=server -f infrastructure/jenkins/namespace.yaml
kubectl apply -f infrastructure/jenkins/namespace.yaml
kubectl kustomize infrastructure/jenkins
kubectl apply --dry-run=server -k infrastructure/jenkins
kubectl apply -k infrastructure/jenkins
kubectl rollout status deployment/jenkins-controller -n jenkins --timeout=600s
kubectl get pods,pvc,svc -n jenkins
```

Confirm the target context, approved revision, no naming conflicts, expected worker label and sufficient capacity. Namespace creation precedes namespaced server-side validation. These are administrator-owned infrastructure operations, not workload deployments by Argo CD.

Provision the application namespace and deployment authorization:

```bash
kubectl apply --dry-run=server -f deploy/bootstrap/namespace.yaml
kubectl apply -f deploy/bootstrap/namespace.yaml
kubectl apply --dry-run=server -f deploy/bootstrap/deployment-rbac.yaml
kubectl apply -f deploy/bootstrap/deployment-rbac.yaml
```

Verify authorization as documented in [security](security.md). Do not give the ordinary build agent or controller broad cluster-admin rights. The application overlay is deployed by Jenkins, not manually applied as part of normal delivery.

## Private Jenkins access and initialization

On the management host:

```bash
kubectl port-forward -n jenkins svc/jenkins-controller 8080:8080 --address=127.0.0.1
```

From the local machine, using the existing private SSH key (replace placeholders with authorized values):

```bash
ssh -i /path/to/private-key -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8080:127.0.0.1:8080 user@management-host
```

Alternatively execute the remote port-forward directly through the SSH command; do not start two forwarding processes on the same remote port. Open `http://localhost:8080/`. Complete the first admin setup, install the plugins, set zero built-in executors, configure the Kubernetes cloud, connect the external Windows build agent, add `dockerhub-credentials`, and create the SCM-backed pipeline as described in [Jenkins configuration](jenkins-configuration.md) and [security](security.md). Verify both execution environments before starting the application job. Keep the SSH tunnel, Java agent process and Docker Desktop running during delivery. Reconnect after controller replacement if needed.

## Application workflow (`Jenkinsfile`)

The pipeline runs on main using `pollSCM('H/2 * * * *')`, serialized execution, a 30-minute timeout, retention of 10 builds and timestamped logs. Initial execution registers declarative job settings. SCM polling does not retry a failed build of the same revision automatically. No webhook or public Jenkins endpoint is required. Manual reruns are appropriate after credential-only or infrastructure corrections; avoid concurrent or redundant builds. Documentation-only changes may trigger the same delivery workflow.

### Application CI — external Windows agent

| Stage | Operation |
|---|---|
| Application CI | Allocate agent labeled `docker-builder`; orchestrate CI stages |
| Checkout | Clean workspace, retrieve repository and resolve exact Git commit |
| Test and Build | Containerized `npm ci`, application tests, production audit and Linux/amd64 image build with source version |
| Runtime Verification | Start restricted container, resolve dynamic loopback port, verify health/readiness, identity, non-root UID and shutdown |
| Container Security Scan | Export image archive, scan with Trivy, gate HIGH/CRITICAL findings, reuse persistent cache and clean archive |
| Publish Image | Bind Jenkins credential, create isolated Docker auth configuration, push commit-tagged image, resolve and verify digest, clean authentication data |
| Validate Manifests | Substitute digest in production Kustomize overlay, render, validate schemas and scan configuration; archive and stash release artifacts |

The Windows implementation is split into `scripts/ci/build.ps1`, `verify-container.ps1`, `scan.ps1`, `publish.ps1` and `validate-manifests.ps1`. The runtime test uses loopback port allocation, 128MiB memory/swap, 0.2 CPU and 128 PIDs with read-only filesystem, dropped capabilities and no-new-privileges. The port-discovery fix uses structured JSON inspection, at most 15 attempts with 2-second delay, explicit running-state and loopback checks. Trivy uses a persistent `jenkins-trivy-cache` Docker volume and the corrected 15-minute timeout. No scan gate was disabled to obtain a passing build.

Publishing uses the same tested image tagged by the source commit. `docker image inspect` obtains repository digests, a SHA256 reference format check guards the artifact, and `docker buildx imagetools inspect` checks registry availability. The isolated registry configuration is cleaned in `finally`; see the credential-handling limitation in [security](security.md). Kustomize renders the production overlay using the selected digest rather than changing Git through a promotion PR. The original overlay placeholder must not be applied directly.

### Continuous delivery — ephemeral Kubernetes agent

| Stage | Operation |
|---|---|
| Deploy to Kubernetes | Provision ephemeral agent using Kubernetes cloud and explicit deployer identity |
| Prepare Deployment | Retrieve stashed artifacts, obtain version-specific kubectl, verify checksum and immutable image reference |
| Server-side Validation | Submit rendered manifests using server-side dry run |
| Deploy Application | Check current main revision against release revision; apply validated manifests |
| Verify Rollout | Wait for Deployment rollout, verify image reference and retrieve resource information |
| Declarative Post Actions | Final status and configured cleanup/reporting |

The controller schedules agents; it is not an application build executor. The deployer is authorized only within the target namespace by administrator-owned RBAC. The release freshness check is conservative: even an unrelated main commit may cause an older release to stop. No Argo CD synchronization or automated rollback is part of this path. Failed upstream gates prevent later mandatory stages from running; Stage View may display skipped downstream cells as red after an upstream failure.

### Release artifacts

| Artifact | Purpose |
|---|---|
| `image-reference.txt` | Registry digest reference identifying the selected image |
| `production.yaml` | Rendered, validated Kubernetes workload manifests |

Jenkins archives/fingerprints the release artifacts and uses stash/unstash to transfer files between external CI and ephemeral CD execution environments. A successful build exposes both artifacts in the job UI. Tags identify the source commit but are not claimed to be registry-enforced immutable. Digest references provide deployment immutability; no signed provenance is asserted.

![Successful end-to-end Jenkins execution](screenshots/07-end-to-end-pipeline-success.png)

*Successful pipeline execution and archived release artifacts. The recorded screenshot may crop some later stages; rollout evidence is documented separately.*

## Release procedure

```bash
git switch main
git pull --ff-only origin main
git switch -c feature/application-change
# Modify application and relevant tests.
git add src/app.js tests/app.test.js
git diff --cached --check
git diff --cached
git commit -m "feat: update application"
git push -u origin feature/application-change
```

Open a PR, review and merge. Observe SCM polling and the new build without manually triggering a duplicate. The observed polling log compares the last built revision with remote `refs/heads/main`; the build #5 console explicitly recorded `Started by an SCM change`. The automatic trigger screenshot shows an executing build rather than the trigger cause itself.

![Automated Jenkins build execution](screenshots/06-jenkins-automated-build-trigger.png)

*Pipeline execution after a main-branch change; console cause is the primary trigger evidence.*

Inspect the successful build, confirm `image-reference.txt` and `production.yaml`, compare the desired Deployment digest with the archived reference, then wait for rollout and independently verify endpoints. An already healthy old Deployment is not sufficient evidence of a new release. If the source revision advances during the run, inspect the freshness gate and let the latest reviewed revision proceed. Do not override a failing security gate to force deployment.

```bash
kubectl get deployment nodejs-jenkins-app -n nodejs-jenkins-app \
  -o jsonpath='{.spec.template.spec.containers[0].image}'
echo
kubectl rollout status deployment/nodejs-jenkins-app -n nodejs-jenkins-app --timeout=120s
kubectl get pods -n nodejs-jenkins-app -o wide
kubectl get pods -n jenkins
```

## Browser verification through SSH

On the administration host:

```bash
kubectl port-forward -n nodejs-jenkins-app svc/nodejs-jenkins-app 8081:80 --address=127.0.0.1
```

On the local machine:

```bash
ssh -i /path/to/private-key -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8081:127.0.0.1:8081 user@management-host
```

Open `http://localhost:8081/`, `/health`, `/ready` and `/api/info`. Restart the remote port-forward when the selected backend is replaced, if necessary. Keep the independent Jenkins tunnel available during delivery. The application uses ClusterIP and default-deny policy; this is administrative access, not public ingress or a normal pod-to-pod connectivity test.

## Troubleshooting order

Identify the first failed mandatory stage in the console, rather than treating every red downstream stage as an independent failure. Check source revision, external agent availability, Docker context, cache, registry access and credential binding before changing pipeline code. Use isolated temporary jobs to diagnose agent or registry behavior; do not repeat expensive full builds for each authentication test. After a targeted change, review a corrective PR, merge and verify the main pipeline. See [verification](verification.md) for the observed incidents and [lifecycle](lifecycle.md) for recovery and decommissioning.
