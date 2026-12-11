# Distributed Jenkins CI/CD Platform — Secure Cloud-Native Application Delivery

**Elevate Labs — Task 2 | Mash-hood Hamid Malik**

A Node.js application delivery platform that tests, builds, verifies, scans and publishes container images using Jenkins and Docker, then deploys validated, digest-pinned manifests directly to Kubernetes. A persistent Kubernetes-hosted controller coordinates an external Windows Docker build agent and ephemeral Kubernetes deployment agents. The implementation extends the internship assignment into a resource-aware, production-oriented delivery platform.

## Assignment requirements

| Requirement | Implementation |
|---|---|
| Jenkins CI/CD pipeline | Repository-managed declarative `Jenkinsfile` |
| Docker integration | Containerized tests, image build, runtime verification and Docker Hub publishing |
| Automated build, test and deploy | Distributed CI stages and explicit Kubernetes CD stages |
| Continuous triggering | Main-branch SCM polling |
| Evidence and documentation | Engineering documents, architecture image and verification screenshots |

## Delivery architecture

![Distributed Jenkins CI/CD architecture](docs/Distributed%20Jenkins%20CI_CD%20Architecture.png)

The external Windows agent and Docker Hub are outside the Kubernetes cluster; the controller and ephemeral deployment agents are inside the `jenkins` namespace. Longhorn provides the controller's persistent storage (not depicted in the image). The diagram is a logical delivery overview, not a literal network boundary diagram. Jenkins applies approved manifests directly; Argo CD does not manage this workload. Browser verification uses private SSH forwarding rather than public exposure.

## Technology stack

Jenkins 2.580.3, Java 21, Jenkins Kubernetes plugin, Node.js, Express, npm, Docker, Docker Desktop, Docker Hub, PowerShell, Bash, Git, GitHub, Trivy, Kustomize, Kubeconform, Kubernetes 1.30.14, containerd, Calico, Longhorn, SSH and WebSocket. The application uses the existing kubeadm cluster, not newly provisioned cloud infrastructure.

## Application endpoints

| Path | Purpose |
|---|---|
| `/` | Jenkins delivery homepage |
| `/health` | Health response |
| `/ready` | Readiness response |
| `/api/info` | Application identity and source commit SHA |
| Unknown path | HTTP 404 |

## Demonstrated lifecycle

Task 1 workloads were decommissioned while retaining their Git repository and registry artifacts. Task 2 reuses the application, tests, hardened Dockerfile and workload configuration in a separate repository. Jenkins infrastructure was provisioned, agents verified independently, and the complete pipeline executed successfully in build #8 after resolving integration failures. A subsequent branding change was deployed and browser evidence captured by the repository owner. See [verification](docs/verification.md) for the recorded release identity and evidence boundaries.

![Successful Jenkins pipeline](docs/screenshots/07-end-to-end-pipeline-success.png)

![Application homepage](docs/screenshots/10a-application-browser-homepage.png)

## Repository guide

- `Jenkinsfile`: declarative CI/CD pipeline and SCM trigger.
- `src/`, `tests/`: application and integration tests.
- `Dockerfile`, `.dockerignore`, `package.json`, `package-lock.json`: container and dependency definitions.
- `scripts/ci/`: PowerShell build, runtime verification, scanning, publishing and manifest validation.
- `infrastructure/jenkins/`: controller, PVC, Service, identities, RBAC and Kustomize composition.
- `deploy/bootstrap/`: administrator-owned application namespace and deployment authorization.
- `deploy/base/`: reusable Deployment, Service and ServiceAccount.
- `deploy/overlays/production/`: environment-specific scheduling, image substitution, quota and network policy.
- `docs/screenshots/`: execution evidence.

## Engineering documentation

- [Architecture and design decisions](docs/architecture.md)
- [Jenkins configuration and distributed agents](docs/jenkins-configuration.md)
- [Security controls and boundaries](docs/security.md)
- [Deployment and operating procedures](docs/deployment.md)
- [Verification, evidence and troubleshooting](docs/verification.md)
- [Release recovery and resource decommissioning](docs/lifecycle.md)

Repository: https://github.com/Mashhood03344/nodejs-jenkins-cicd

Registry: https://hub.docker.com/r/mashhood101/nodejs-jenkins-app

## Scope

Production-oriented practices were exercised on a shared cluster, single controller and single application replica. The pipeline is repository-driven but not continuous GitOps reconciliation. No claim of high availability, zero downtime, public ingress, automated rollback, signed provenance, comprehensive disaster recovery or full production readiness is made. The engineering documents distinguish verified behavior from intended controls and future improvements.
