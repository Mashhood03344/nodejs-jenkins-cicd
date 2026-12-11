# Verification and evidence

## Test record

| Test | Observed result |
|---|---|
| Task 1 decommissioning | Application, AppProject and namespace removed; unrelated Argo CD applications remained Synced/Healthy |
| Jenkins bootstrap | Controller, Service and Longhorn PVC provisioned from committed manifests |
| Controller persistence | Configuration retained across controller restart |
| Kubernetes cloud connection | Connected to Kubernetes v1.30.14 with certificate checks retained |
| Ephemeral agent | Independent verification pipeline succeeded; agent provisioning and cleanup exercised |
| External Windows agent | WebSocket connected; Docker environment verification passed |
| Deployment RBAC | Expected yes/no/no/no results for deployment scope, ordinary agent and direct Secret reads |
| Application tests | Seven tests passed in recorded CI runs |
| Production dependency audit | Zero reported vulnerabilities in recorded audit |
| Docker image build | Commit-tagged application image built |
| Container runtime | Port-discovery correction passed; application checks and shutdown gate passed |
| Trivy image scan | HIGH/CRITICAL gate passed following timeout correction |
| Registry authorization | Pull and push granted in registry token claims |
| Independent registry publishing | Diagnostic image push succeeded with digest returned |
| Automated SCM trigger | Build #5 console recorded SCM change |
| Kustomize / Kubeconform / Trivy config | Manifest validation stage passed in successful delivery |
| Archived release artifacts | `image-reference.txt` and `production.yaml` visible in successful job |
| Server-side validation and application deployment | Passed in build #8 |
| Kubernetes rollout | Deployment successfully rolled out; 1/1 available |
| Application pod | Running, Ready, zero restarts on intended worker |
| Application resource usage | 2m CPU and 23Mi memory at observation |
| NetworkPolicy / ResourceQuota | Both present in target namespace |
| Ephemeral deployment agent cleanup | Only persistent controller listed after delivery |
| HTTP endpoint responses | Homepage, health, readiness and version HTTP 200; unknown path HTTP 404 |
| Branding release | Subsequent deployment and browser captures reported by owner |
| Final decommissioning | Planned; not yet verified |

## Release identity and execution evidence

Build #8 successfully completed after the registry publishing correction was merged. The previous failures had blocked downstream stages instead of releasing unverified images. The following values are from the independent terminal verification of that build, not a claim about the later branding release.

| Item | Recorded value |
|---|---|
| Source commit | `8f398414c9040cfedd858ccdf345c6b09a0ebd2e` |
| Registry repository | `mashhood101/nodejs-jenkins-app` |
| Desired registry digest | `sha256:e5371ded5fcbca2d5303e1113ba411e9ff4ca4016c741b36fc0ffc9ae68cdb3d` |
| Deployment | `nodejs-jenkins-app` |
| Namespace | `nodejs-jenkins-app` |
| Service | ClusterIP, port 80 |
| Pod state | Running, 1/1 Ready, zero restarts |
| Controller state | Running, 1/1 Ready, zero restarts |
| Application CPU / memory | 2m / 23Mi |
| Worker CPU / memory | 17% / 90% |
| Control-plane CPU / memory | 18% / 40% |

The metrics are point-in-time observations, not performance benchmarks or load-based rightsizing. Worker memory headroom remains limited. The Deployment digest and source version were recorded; an independent runtime `imageID` and archived digest comparison should be performed for the final release if not already captured. The branding release is reported successful; the exact new revision is not available in the inspected logs.

![Successful Jenkins delivery](screenshots/07-end-to-end-pipeline-success.png)

*Successful job and release artifacts. The available earlier image cropped later columns; the independent Kubernetes evidence establishes rollout.*

![Kubernetes rollout verification](screenshots/08-kubernetes-rollout-verification.png)

*Deployment, pod, Service, quota, NetworkPolicy, digest, controller state and metrics.*

## Automated triggering evidence

The Git polling log successfully queried remote main and returned `No changes` when the last built SHA matched the remote head, even though that build had failed. This confirms polling and revision comparison, not automatic retries. Build #5 explicitly recorded `Started by an SCM change` following the timeout-fix merge. Earlier failures to trigger before a manual build were not conclusively explained. The screenshot shows a running build; the console cause is the direct evidence of SCM triggering.

![Automatic build execution](screenshots/06-jenkins-automated-build-trigger.png)

*Main-branch build executing following SCM change.*

## Application endpoint verification

| Endpoint | Expected and observed status | Result |
|---|---|---|
| `/` | 200 | Application HTML returned |
| `/health` | 200 | `{"status":"healthy"}` |
| `/ready` | 200 | `{"status":"ready"}` |
| `/api/info` | 200 | Application identifier and source SHA |
| `/nonexistent` | 404 | Resource not found |

The first successful release still returned inherited Task 1 homepage branding and the application identifier `nodejs-demo-app`. The source change subsequently replaced the homepage text with `Release 2.0 - Jenkins Automated Deployment` and `Jenkins | Docker | Kubernetes | Longhorn`. The existing API identity and tests were intentionally retained. The browser screenshots belong to the later branding release, while terminal evidence may show the earlier verified release. They must not be treated as the same source revision without comparison.

![Terminal endpoint verification](screenshots/09-application-terminal-verification.png)

*HTTP health, readiness, version and error-response evidence.*

![Application browser homepage](screenshots/10a-application-browser-homepage.png)

*Updated Jenkins delivery branding through private forwarding.*

![Application browser health](screenshots/10b-application-browser-health.png)

*Application health response through browser.*

![Application browser version](screenshots/10c-application-browser-version.png)

*Application identity and release source revision.*

## Reproducible deployment and runtime evidence

On the authorized Kubernetes administration host:

```bash
kubectl get deployment,pods,svc,networkpolicy,resourcequota -n nodejs-jenkins-app -o wide
kubectl rollout status deployment/nodejs-jenkins-app -n nodejs-jenkins-app --timeout=120s
kubectl get deployment nodejs-jenkins-app -n nodejs-jenkins-app -o jsonpath='{.spec.template.spec.containers[0].image}'
echo
kubectl get pods,pvc -n jenkins
kubectl top pods -n nodejs-jenkins-app
kubectl top nodes
```

Compare the configured digest against the archived `image-reference.txt` from the corresponding successful build. For additional identity and runtime checks (not all independently repeated in Task 2):

```bash
kubectl get endpointslices -n nodejs-jenkins-app -l kubernetes.io/service-name=nodejs-jenkins-app
POD=$(kubectl get pods -n nodejs-jenkins-app -l app.kubernetes.io/name=nodejs-jenkins-app -o jsonpath='{.items[0].metadata.name}')
kubectl get pod "$POD" -n nodejs-jenkins-app -o jsonpath='{.status.containerStatuses[0].imageID}'
kubectl exec -n nodejs-jenkins-app "$POD" -- id
kubectl exec -n nodejs-jenkins-app "$POD" -- cat /proc/1/status | grep -E '^(Uid|Gid|CapInh|CapPrm|CapEff|CapBnd|CapAmb|NoNewPrivs|Seccomp):'
kubectl exec -n nodejs-jenkins-app "$POD" -- sh -c 'test ! -e /var/run/secrets/kubernetes.io/serviceaccount/token'
```

Select the current ready release pod if multiple pods exist during rollout. The optional commands inspect workload identity and runtime restrictions; no new test results are claimed from these commands. See [security](security.md) for the observed RBAC tests.

With the application port-forward running on remote loopback port 8081:

```bash
curl -i http://127.0.0.1:8081/
curl -i http://127.0.0.1:8081/health
curl -i http://127.0.0.1:8081/ready
curl -i http://127.0.0.1:8081/api/info
curl -i http://127.0.0.1:8081/nonexistent
```

The administrative forwarding path does not prove ordinary ClusterIP network connectivity or policy enforcement. Detailed negative network tests performed for Task 1 are not claimed as new Task 2 results.

## Troubleshooting and engineering decisions

### Jenkinsfile compilation and plugin initialization

The first builds failed before stages ran because `timestamps()` was not recognized. Installed Timestamper 1.32; the same error persisted until a controlled controller restart. Reconnected the private forwarding path and external agent and verified successful compilation. Configuration persisted on Longhorn. The exact internal extension-loading cause was not established; no pipeline timestamp option was removed.

### Dynamic container port discovery

Build #3 failed when `docker port` produced no usable binding and PowerShell called `.Split()` on an empty result. Manual reproduction confirmed a running container, exposed port 3000/tcp, loopback host port 53536, successful application startup and no OOM. The original transient condition was not conclusively reproduced. The corrective branch `fix/container-runtime-port-discovery` replaced text parsing with structured `docker inspect` JSON, bounded retries, running-state checks and explicit failure diagnostics. Build #4 passed runtime verification in 11 seconds. No container security restriction was relaxed.

### Trivy scanning timeout

Build #4 reached Trivy but exceeded the default five-minute scanning timeout; downloading approximately 147.57 MiB of vulnerability data consumed about four minutes and forty seconds. No completed vulnerability result was available from that failure. Branch `fix/trivy-scan-timeout` increased image and configuration scan timeouts to 15 minutes while preserving the HIGH/CRITICAL gate and persistent cache. Subsequent scans passed and reused the database cache. No scanning policy was bypassed.

### Docker authentication provider degradation

Build #5 reached publishing but Docker Hub rejected authentication. Account/profile and token management pages also returned provider errors; the official status page reported degraded authentication. Existing pipeline and credentials were preserved during investigation. After the provider incident resolved, the same Jenkins error persisted, so the outage was not accepted as a complete root-cause explanation. No causal link to every authentication failure is proven.

### Credential update and non-interactive Docker CLI authentication

Local interactive `docker login` succeeded with the intended token while Jenkins non-interactive login returned unauthorized. A stale Jenkins CSRF crumb produced HTTP 403 during credential editing; a fresh session was used without disabling CSRF. A temporary username/password credential (`dockerhub-credentials-test`) and isolated `dockerhub-auth-verification` job allowed investigation without repeating complete application builds.

| Diagnostic | Result / outcome |
|---|---|
| Local interactive Docker login | Passed |
| Jenkins binding, expected username, nonempty token, whitespace checks | Passed; did not by itself prove token correctness |
| Fresh test credential and PowerShell UTF-8 stdin | Docker login failed |
| Direct process standard input | Docker login failed |
| Default Docker Desktop context/configuration | Docker login failed despite Engine connectivity |
| Registry token API | Token received; initial test did not verify authorization claims |
| Registry token claim inspection | Pull and push granted for the target repository |
| Temporary Docker auth configuration and actual image push | Passed; diagnostic tag `auth-verification-7` returned digest |

The successful diagnostic push returned `sha256:0b6895eb8589ab47b167e9464b45c3b984f98e5d170da9460721e158807880bd`. Branch `fix/docker-registry-authentication` incorporated the verified temporary authentication configuration into `publish.ps1`, preserving Jenkins credential binding, digest verification, environment restoration and cleanup. The permanent credential ID remained `dockerhub-credentials`; build #8 then completed successfully. The precise reason the non-interactive Docker login path failed remains unresolved. This is a verified alternative, not a proven underlying CLI bug or credential-storage defect. Base64 credential handling limitations are documented in [security](security.md).

### Additional engineering decisions

| Issue | Resolution / outcome |
|---|---|
| Previous deployment consuming shared resources | Controlled cascading Argo CD deletion; preserved manifests and registry |
| Worker memory headroom | External Docker builds instead of in-cluster privileged build runtime |
| Explicit deployment assignment requirement | Direct Jenkins deployment, not Argo CD application reconciliation |
| Controller execution risk | Built-in executors set to zero |
| Agent connectivity without public exposure | Inbound WebSocket through SSH tunnel / internal ClusterIP |
| Deployment authorization | Separate administrator bootstrap and target namespace RoleBinding |
| Registry troubleshooting cost | Component-specific temporary pipeline, API claim verification and isolated actual push |
| Downstream red stage cells | Inspect first failing console stage; skipped stages are not independent failures |
| Inherited homepage branding | Reviewed application-only change; subsequent deployment reported successful |
| Screenshot numbering | Consolidated to a single sequence with suffixes for related captures |

## Screenshot evidence index

All screenshots belong in `docs/screenshots/`, with paths relative to this document. The architecture image is separate in `docs/`. Captions elsewhere in the engineering documentation explain each screenshot's role.

| Screenshot | Evidence |
|---|---|
| [01-external-docker-agent-online.png](screenshots/01-external-docker-agent-online.png) | External Windows agent connected |
| [02-dockerhub-credential-configuration.png](screenshots/02-dockerhub-credential-configuration.png) | Credential listing without secret values |
| [03-docker-agent-verification.png](screenshots/03-docker-agent-verification.png) | Independent Docker agent verification |
| [04-deployment-rbac-verification.png](screenshots/04-deployment-rbac-verification.png) | Positive and negative deployment authorization |
| [05a-jenkins-pipeline-general-configuration.png](screenshots/05a-jenkins-pipeline-general-configuration.png) | General pipeline configuration |
| [05b-jenkins-pipeline-scm-configuration.png](screenshots/05b-jenkins-pipeline-scm-configuration.png) | SCM definition and main branch |
| [06-jenkins-automated-build-trigger.png](screenshots/06-jenkins-automated-build-trigger.png) | Executing build; console establishes trigger cause |
| [07-end-to-end-pipeline-success.png](screenshots/07-end-to-end-pipeline-success.png) | Successful pipeline and artifacts |
| [08-kubernetes-rollout-verification.png](screenshots/08-kubernetes-rollout-verification.png) | Live workload, digest and rollout |
| [09-application-terminal-verification.png](screenshots/09-application-terminal-verification.png) | Terminal HTTP endpoint results |
| [10a-application-browser-homepage.png](screenshots/10a-application-browser-homepage.png) | Updated homepage |
| [10b-application-browser-health.png](screenshots/10b-application-browser-health.png) | Browser health response |
| [10c-application-browser-version.png](screenshots/10c-application-browser-version.png) | Browser version response |
| [11a-jenkins-kubernetes-cloud-configuration.png](screenshots/11a-jenkins-kubernetes-cloud-configuration.png) | Cloud API and namespace |
| [11b-jenkins-kubernetes-cloud-connectivity.png](screenshots/11b-jenkins-kubernetes-cloud-connectivity.png) | Authentication and WebSocket |
| [11c-jenkins-kubernetes-cloud-advanced-configuration.png](screenshots/11c-jenkins-kubernetes-cloud-advanced-configuration.png) | Cloud lifecycle settings |

## Verification boundaries

The 16 screenshot filenames follow the agreed final sequence. The owner reports capturing all six new browser/cloud screenshots; their actual contents and latest release identity were not independently inspected when this documentation was prepared. Some earlier screenshots show intermediate settings or cropped stages and must be interpreted with the console and terminal logs. Verify all relative paths and visually inspect images for secrets before submission. The historical Task 1 documents served as a formatting and inherited-design reference, not proof that every Task 1 test or control was independently repeated in Task 2.

No public ingress, ordinary cross-pod network verification, exhaustive admission testing, signed provenance, automated rollback, zero-downtime guarantee, load or HA testing, full disaster recovery or completed Task 2 decommissioning is claimed. The underlying Docker CLI authentication failure remains unconfirmed despite the validated publishing alternative. The task is complete at the application delivery level; documentation merge, submission and controlled resource removal remain closure activities.
