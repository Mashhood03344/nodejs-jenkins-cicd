# Architecture and design decisions

## Responsibilities and trust boundaries

| Component | Responsibility |
|---|---|
| Developer | Feature branches, reviewed PRs and controlled configuration changes |
| GitHub | Source code, pipeline definition, infrastructure manifests and revision history |
| Jenkins controller | Orchestration, SCM polling, credentials, scheduling and agent lifecycle |
| Longhorn | Persistent Jenkins home, plugins, configuration and build history |
| External Windows agent | Checkout, containerized tests, audit, Docker build, runtime checks, scan, publish and manifest validation |
| Docker Hub | Retain commit-tagged images and serve immutable digest references |
| Kubernetes plugin | Provision ephemeral agent pods using controller authorization |
| Deployment agent | Retrieve validated artifacts, server-side validation, apply and rollout verification |
| Kubernetes | Admission, scheduling, workload lifecycle, probes and quotas |
| Containerd / Calico | Container execution and network policy enforcement |
| Kustomize / Kubeconform / Trivy | Manifest composition, schema and security checks |

![Delivery architecture](Distributed%20Jenkins%20CI_CD%20Architecture.png)

*Logical architecture. Docker Hub and the external Windows build machine are external to the cluster despite their placement in the illustration. Longhorn storage is described below. Artifact transfer is through Jenkins stash/unstash, and Kubernetes pulls images from Docker Hub by digest.*

## Infrastructure selection and reuse

The existing kubeadm cluster provides a control-plane and worker running Kubernetes v1.30.14. No Docker daemon or host runtime socket was introduced on the Kubernetes nodes for CI. Task 1's Argo CD Application was deleted with cascading resource cleanup, followed by its AppProject and application namespace; source code, manifests and registry artifacts were preserved. Shared Argo CD, Traefik, Longhorn, monitoring and unrelated workloads and volumes were left intact. Task 2 uses a separate GitHub repository and public Docker Hub repository (`mashhood101/nodejs-jenkins-app`) to distinguish Jenkins artifacts from the GitHub Actions releases.

The worker was already at approximately 79–80% memory utilization before controller provisioning; a later application verification recorded 90% worker memory and 40% control-plane memory. The external Windows build agent offloads build, testing and security scanning rather than introducing privileged Docker-in-Docker or mounting a host container runtime socket. No local Node.js installation is needed because application tests run in containers. Existing scheduling constraints and unrelated workloads are retained. Metrics are snapshots rather than capacity guarantees.

## Controller design and persistence

| Setting | Configuration |
|---|---|
| Namespace / Deployment | `jenkins` / `jenkins-controller` |
| Image | `jenkins/jenkins:2.580.3-jdk21` (version tag, not digest pinning) |
| Replicas / strategy | 1 / Recreate |
| Revision history / termination grace | 2 / 60s |
| Node selector | `kubernetes.io/hostname: vmi3039186` |
| JVM heap | `-Xms256m -Xmx512m` |
| CPU requests / limits | 200m / 1000m |
| Memory requests / limits | 512Mi / 1024Mi |
| Ephemeral storage requests / limits | 256Mi / 1Gi |
| Service | ClusterIP, TCP 8080 |
| PVC | `jenkins-home`, 5Gi, ReadWriteOnce, `longhorn-sc` |
| Mount | `/var/jenkins_home` |
| Built-in executors | 0 |

The controller runs as UID/GID 1000 with `fsGroup: 1000`, `fsGroupChangePolicy: OnRootMismatch`, RuntimeDefault seccomp, dropped capabilities and disabled privilege escalation. The writable Jenkins home is required for configuration and plugins. Recreate avoids intentionally overlapping controller instances using the same RWO storage. Startup, readiness and liveness HTTP probes target `/login`: startup every 10s with failure threshold 60, readiness every 10s with threshold 3, liveness every 30s with threshold 3; all have 5s timeout. The controller token was initially disabled and subsequently enabled for in-cluster Kubernetes cloud authentication, using namespaced RBAC.

Longhorn persistence retained configuration across a controller restart during Timestamper troubleshooting. This is pod-replacement persistence, not a tested backup/restore or HA guarantee. The storage class uses Delete reclaim policy; see [lifecycle](lifecycle.md) before deletion.

## Distributed execution

The persistent controller orchestrates jobs and does not run application builds itself. The external permanent Windows agent uses Docker Desktop Linux containers and one executor. Dynamic Kubernetes deployment agents connect back through WebSocket and are removed after execution. The controller's ServiceAccount manages agent pods, while deployment authorization is assigned separately to `jenkins-deployer`. Ordinary agent identity `jenkins-build-agent` is not authorized to create application Deployments. See [Jenkins configuration](jenkins-configuration.md) and [security](security.md).

## Configuration composition and workload design

`deploy/base/kustomization.yaml` includes Deployment, Service and ServiceAccount. The production overlay assigns the namespace, adds ResourceQuota and default-deny NetworkPolicy, uses a defensive image placeholder replaced at release time by the registry digest, and applies the worker node selector `node-role.kubernetes.io/worker: worker1`. The namespace and deployment Role/RoleBinding are administrator-owned bootstrap resources, separate from the release overlay. The Service is internal ClusterIP port 80 targeting application port 3000.

The reused application design uses a single replica, revision history limit 3, progress deadline 180s, minimum readiness duration 10s, RollingUpdate maxSurge 1/maxUnavailable 0 and termination grace 30s. Startup `/health` every 2s (threshold 15), readiness `/ready` every 5s (threshold 2), liveness `/health` every 10s (threshold 3), with 2s timeouts, are inherited design settings; confirm against the final Deployment manifest before reuse. Node.js handles SIGTERM/SIGINT, withdraws readiness and closes the HTTP server with bounded shutdown fallback. RollingUpdate does not establish zero downtime, particularly with limited worker capacity.

Per-pod requests are 50m CPU, 64Mi memory and 32Mi ephemeral storage; limits 200m, 128Mi and 128Mi. The namespace quota allows four pods and two Services, aggregate requests 200m/256Mi/128Mi and aggregate limits 800m/512Mi/512Mi (CPU/memory/storage). The workload is Burstable; quota is an admission budget, not reserved node capacity.

## Release governance and access model

Changes use separate branches, reviewed diffs, PRs and merge to main. Jenkins polls main approximately every two minutes and serializes the pipeline. It publishes tested images tagged with the source commit, renders manifests using the registry digest, validates them and transfers the release artifacts to the deployment agent. The release freshness check guards against deploying an obsolete revision if main has advanced; it is not cryptographic provenance or exhaustive race protection. Documentation-only commits can trigger builds. This task uses direct Jenkins deployment rather than GitOps promotion or automated reconciliation; no separate GitHub Actions pipeline is required.

Jenkins and the application have internal ClusterIP services. Access uses key-authenticated SSH and loopback-bound Kubernetes port forwarding. The external Java agent connects over the Jenkins tunnel using WebSocket; Kubernetes agents use the internal controller URL. The application has no public ingress. Administrative port forwarding reaches a selected backend and does not prove ordinary ClusterIP traffic or NetworkPolicy allowance. Reconnect forwarding after backend replacement if needed.

## Tradeoffs and residual limitations

A single controller, shared worker, external manually connected Windows agent, single application replica and public registry are deliberate scope choices. UI configuration is manual rather than Jenkins Configuration as Code. Agent availability depends on Docker Desktop, Java and SSH connectivity. Internal Jenkins HTTP traffic lacks application-level TLS. Stronger admission enforcement, isolated build hosts, redundant capacity, signed provenance/SBOM, monitoring/SLOs, progressive delivery and tested backup/restore are future improvements, not implemented capabilities.
