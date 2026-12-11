# Security controls

## Supply chain and CI

The application and hardened multi-stage Dockerfile are reused from Task 1. Dependencies are locked in `package-lock.json`; `npm ci` installs locked dependencies, `npm test` executes HTTP integration tests, and the production dependency audit is a release gate. Build and test execute using containers rather than a local Node installation. The image runs Node as non-root and uses a source SHA version and OCI revision/source metadata. Unneeded runtime tooling was removed in Task 1; confirm inherited base-image references and runtime contents against the final Dockerfile before reuse. No GitHub Actions or Dependabot workflow is claimed for Task 2.

Runtime verification starts the built image with read-only filesystem, dropped capabilities, no-new-privileges, 128MiB memory and memory-swap limits, 0.2 CPU, 128 PIDs and a dynamically allocated loopback port. It checks health/readiness, application identity, source version, non-root UID and graceful shutdown/exit. Structured Docker inspection with bounded port-discovery retries and running-state checks replaced fragile text parsing. Temporary verification containers are removed.

Trivy image scanning gates HIGH/CRITICAL findings according to the configured policy. The image archive is scanned before publishing, with a persistent Docker volume `jenkins-trivy-cache` and 15-minute timeout. Kubernetes manifests are rendered with Kustomize, checked with Kubeconform against Kubernetes schemas and scanned with Trivy configuration scanning. Server-side dry-run validation precedes apply. Failed mandatory stages prevent downstream publishing/deployment. Passing these gates does not establish absence of all vulnerabilities or cryptographic provenance.

## Repository and credential controls

Infrastructure, pipeline and application changes use dedicated branches, reviewed diffs and PRs merged into main. The Jenkins job tracks main and serializes executions; no independent GitHub PR-validation workflow or enforced repository ruleset is asserted for Task 2. Restrict Jenkins job configuration and repository write access to trusted maintainers. The pipeline does not grant itself its bootstrap deployment authorization.

| Credential setting | Value |
|---|---|
| Kind | Username with password |
| ID | `dockerhub-credentials` |
| Scope | Global |
| Username | `mashhood101` |
| Password | Docker Hub personal access token, not account password |
| Required permissions | Read and Write; Delete not required |
| Binding | `DOCKERHUB_USERNAME` / `DOCKERHUB_TOKEN` |

![Docker Hub credential configuration](screenshots/02-dockerhub-credential-configuration.png)

*Credential identifier and description; no token values displayed.*

The token is injected in the publishing stage. The original non-interactive Docker login failed even after local interactive login and registry API authorization succeeded. The verified alternative creates an isolated temporary Docker configuration outside the workspace, with Base64-encoded username/token under Docker Hub's registry auth entry. Docker push uses that configuration; the script verifies the immutable registry digest, restores the original Docker environment and removes the temporary directory in `finally`. No login or logout of the personal Docker credential store is required for the normal publishing mechanism. Do not print or archive this configuration.

Base64 is not encryption. Jenkins masking is not protection against malicious jobs, and recoverable temporary credential data may survive abrupt host/process termination. Restrict the local agent account and temp-directory access; use a dedicated trusted build host and credential helper or ephemeral secret mechanism for stronger production isolation. Global credential scope is a deliberate limited-task choice, not least-scope credential isolation. CSRF protection was retained when a stale crumb caused a credential update error. No authentication bypass was used.

## Kubernetes identities and RBAC

| Identity | Responsibility |
|---|---|
| `jenkins-controller` | Kubernetes cloud agent provisioning, authenticated in-cluster |
| `jenkins-build-agent` | Ordinary agent identity without application deployment authorization |
| `jenkins-deployer` | Explicit namespace-scoped application deployment identity |
| Application ServiceAccount | Dedicated workload identity; no CI publishing credential |

The controller Role `jenkins-agent-manager` and RoleBinding are scoped to `jenkins`. The controller token is mounted for cloud API access. The ordinary agent identity is separate from the deployment identity; no deployment ClusterRoleBinding is required.

| Controller resource | Verbs |
|---|---|
| `pods` | create, delete, get, list, watch, patch |
| `pods/exec` | create, get |
| `pods/log` | get, list, watch |
| `events` | get, list, watch |

`pods/exec` authorizes commands inside containers, `pods/log` permits log retrieval, and events support provisioning diagnostics; none delegates the Deployment controller's reconciliation responsibilities to Jenkins. The permissions are those of the configured Role, not a claim that every verb is independently necessary.

The deployment Role and RoleBinding are in `deploy/bootstrap/deployment-rbac.yaml` because authorization belongs to the target application namespace. The RoleBinding references the deployer ServiceAccount in `jenkins`. An administrator applies bootstrap resources before pipeline execution.

| Authorization test | Observed |
|---|---|
| Deployer creates Deployments in `nodejs-jenkins-app` | yes |
| Deployer creates Deployments in `kube-system` | no |
| Ordinary agent creates Deployments in application namespace | no |
| Deployer directly gets Secrets in application namespace | no |

![Deployment RBAC verification](screenshots/04-deployment-rbac-verification.png)

*Positive and negative authorization checks using ServiceAccount impersonation.*

These checks establish only the tested boundaries. Permission to create pods can allow selection of more privileged ServiceAccounts; workload creation may allow indirect secret access or privilege escalation. Stronger admission-level identity binding, pod-template restrictions and separate trusted execution domains remain future hardening. Do not claim that denial of direct Secret reads prevents every access path.

## Kubernetes and Jenkins hardening

| Control | Configuration / evidence |
|---|---|
| Controller execution | Non-root UID/GID 1000, fsGroup 1000, RuntimeDefault seccomp, drop ALL, no privilege escalation |
| Controller resources | CPU, memory, JVM heap and ephemeral storage boundaries; probes |
| Application runtime | Reused non-root, read-only, capability and privilege restrictions; container runtime verification passed |
| Application identity | Dedicated ServiceAccount; inherited token-automount restrictions should be checked in final manifest |
| Image deployment | Registry SHA256 digest rather than mutable tag |
| Network | Namespace-wide default-deny NetworkPolicy present |
| Resources | Requests, limits and ResourceQuota including ephemeral storage |
| Deployment scope | Application namespace Role/RoleBinding; separate administrator bootstrap |
| Agent execution | Zero controller executors, dedicated external builder, ephemeral deployment agents |
| Kubernetes API | Certificate verification retained |
| Jenkins administration | Private SSH forwarding, CSRF protection retained, no public dashboard |
| Runtime access | No Kubernetes host runtime socket mount or privileged in-cluster Docker daemon |

Application per-pod requests: 50m CPU, 64Mi memory, 32Mi ephemeral storage; limits 200m, 128Mi, 128Mi. Namespace quota: four pods, two Services, aggregate requests 200m/256Mi/128Mi and limits 800m/512Mi/512Mi respectively. Controller configuration is detailed in [architecture](architecture.md).

## Network and administrative access

The application has no public ingress. Administrative access uses key-authenticated SSH and loopback-bound forwarding. Private keys, agent secrets, tokens and unnecessary infrastructure addresses must not be published. The controller uses an internal HTTP service for WebSocket agent communication; application-level TLS is not implemented. The default-deny NetworkPolicy is present, but Task 1's detailed negative network tests and kernel-level runtime tests were not independently repeated in Task 2. Administrative forwarding and node health probes do not establish ordinary pod-to-pod or ClusterIP network access.

## Residual risks

No signed artifact provenance, SBOM attestation, comprehensive admission negative testing, penetration testing, public TLS endpoint, full disaster recovery or high availability is claimed. Version tags are not necessarily immutable; application deployment uses the digest. The external Windows agent has significant privileges over its local Docker environment. Jenkins UI state is not entirely declarative. The stale-release check is not a substitute for authorization or cryptographic artifact verification. See [lifecycle](lifecycle.md) for safe resource removal and credential handling.
