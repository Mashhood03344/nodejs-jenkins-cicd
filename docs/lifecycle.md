# Release recovery and resource decommissioning

## Release inventory and recovery boundaries

The first independently verified successful application deployment used source commit `8f398414c9040cfedd858ccdf345c6b09a0ebd2e` and registry digest `sha256:e5371ded5fcbca2d5303e1113ba411e9ff4ca4016c741b36fc0ffc9ae68cdb3d`. Jenkins build #8 archived `image-reference.txt` and `production.yaml`. The repository owner subsequently reported a successful branding release; its exact digest and commit should be obtained from the corresponding build and browser version evidence rather than inferred from build #8.

Unlike Task 1, direct Jenkins deployment does not use GitOps desired-state reconciliation or a separate promotion PR. No automated rollback or independently executed rollback/restoration test is claimed for Task 2. The following recovery procedures are proposed operating guidance, not observed execution evidence.

## Reviewed release recovery

For application regressions, prefer a reviewed Git revert or corrective branch from current main. Retain previous images and release artifacts. Revert the relevant source change without reverting unrelated security or pipeline corrections, review the diff and merge the PR. Jenkins builds the new revert revision, runs the same tests and security gates, publishes a new source-tagged artifact and deploys it by digest. Verify the successful pipeline, selected digest and expected application behavior. This creates a new release identity rather than reusing the old source SHA.

If an incident requires redeploying a previously validated immutable artifact, use an authorized, reviewed recovery operation based on the exact archived manifest and registry digest. First disable the application job and confirm no running or queued builds; verify target context, namespace, artifact availability, compatibility and required authorization. Perform server-side dry run before applying the reviewed archived workload manifest. Confirm the desired image, runtime identity, rollout and all application endpoints. A later ordinary Jenkins run may overwrite this recovery release; reconcile the intended source change through Git before re-enabling automated delivery. No automated recovery job is supplied by this task. Do not apply the repository's defensive placeholder or casually invoke live rollback in parallel with Jenkins.

## Controlled decommissioning

Decommission only after the final documentation PR is merged, required evidence and release artifacts are preserved, and the internship submission is complete. A documentation-only merge can trigger an additional pipeline run. Either allow that approved run to complete or disable the job deliberately before removal. Do not change shared Argo CD, Traefik, monitoring, Kubernetes nodes or unrelated Longhorn volumes.

### 1. Quiesce delivery and preserve evidence

Disable `nodejs-application-cicd` in Jenkins and confirm no builds are running or queued. Preserve relevant console logs, `image-reference.txt`, `production.yaml`, screenshots and reviewed repository revisions. Delete temporary verification jobs (`dockerhub-auth-verification`, `docker-agent-verification`, `kubernetes-agent-verification`) only after preserving needed evidence. Remove `dockerhub-credentials-test` after confirming the main job no longer references it. Disconnect the external Java agent and stop task-specific application forwarding; retain the Jenkins administration tunnel until Jenkins cleanup is finished.

The diagnostic registry tag `auth-verification-7` is not a release artifact. Remove only that tag if still present and no consumer depends on it; do not delete the image repository or commit-tagged release images. Do not use global Docker prune commands on a shared machine. If retiring a dedicated Jenkins token, revoke it only after confirming no other workflow depends on it; preserve Task 1 credentials where still needed.

### 2. Inventory task-owned resources

On the administration host, confirm the intended cluster and inspect namespaces, agent pods, PVC and backing PV before deleting anything:

```bash
kubectl config current-context
kubectl get deployment,pods,svc,networkpolicy,resourcequota -n nodejs-jenkins-app
kubectl get role,rolebinding,sa -n nodejs-jenkins-app
kubectl get deployment,pods,svc,role,rolebinding,sa,pvc -n jenkins
kubectl get pv
kubectl get pvc -A
kubectl get applications,appprojects -n argocd
kubectl top nodes
```

Confirm both namespaces contain only task-owned resources, no deployment agents remain and the Jenkins PVC maps to the expected Longhorn volume. Preserve the before-state of shared resources. If a namespace contains unrelated resources, do not delete it wholesale.

### 3. Make an explicit Jenkins storage decision

The `jenkins-home` claim is 5Gi, RWO, Longhorn-backed, using `longhorn-sc` with Delete reclaim policy. Namespace/PVC deletion can permanently remove Jenkins configuration, credentials, plugins and build history. Decide whether a secure backup is needed, or whether data may be discarded. A backup may contain encrypted credentials and associated keys; restrict access and do not place it in the public repository. Validate backup recoverability if retaining Jenkins state is a requirement. No backup/restore exercise was completed for this task.

If retaining a backup or volume, complete the approved storage-retention procedure and verify it before deleting the PVC or namespace. Do not assume namespace deletion preserves the underlying volume. If the explicit decision is to discard task data, proceed only after evidence and required artifacts are preserved.

### 4. Remove the task namespaces (only after approval)

The following is the deletion path for an explicitly approved disposable Jenkins volume and task-exclusive namespaces:

```bash
kubectl delete namespace nodejs-jenkins-app --wait=true --timeout=180s
kubectl delete namespace jenkins --wait=true --timeout=300s
```

Namespace deletion removes namespaced workload resources, deployment RBAC, controller resources and PVC. The storage provisioner handles the backing volume according to its reclaim policy. Do not delete unrelated PVs or force-remove finalizers. If deletion stalls, inspect namespace conditions, PVC/PV state and Longhorn health before further action. Stop the remaining task-specific Jenkins tunnel after controller removal.

### 5. Verify shared infrastructure and final state

```bash
kubectl get namespaces
kubectl get applications,appprojects -n argocd
kubectl get deployment -A
kubectl get pods -n longhorn-system
kubectl get pv
kubectl get pvc -A
kubectl get nodes
kubectl top nodes
```

The task namespaces should be absent; the approved Jenkins volume disposition should be confirmed separately in Longhorn. Existing Argo CD applications, ingress, monitoring, data-platform workloads and unrelated persistent volumes must remain healthy and unchanged. Compare with the before-state; a decrease in resource use is not guaranteed at an individual metrics sample. Retain the GitHub repository, manifests, documentation and registry release images. Local diagnostic images/cache may be removed selectively if no future task requires them.

## Lifecycle status

Application delivery and endpoint verification were completed. The final documentation and resource decommissioning are closure activities; deletion, post-deletion health checks, backup and recovery must not be represented as completed without corresponding evidence. The committed infrastructure manifests remain available for future recreation using [deployment](deployment.md).
