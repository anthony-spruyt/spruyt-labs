# kyverno - Policy Engine

## Overview

Admission controller for the cluster's mutating and validating policies (see [kyverno-policies](../policies/README.md)). Its webhooks use `failurePolicy: Fail`, so while the admission controller is down, create/update requests for matched resources are rejected cluster-wide.

## Operations

- **`kube-system` and `kyverno` are never mutated.** The chart excludes both from the webhooks to avoid a control-plane deadlock, so no policy - including the HelmRelease defaults - applies to resources there. Set fields explicitly.
- **Pods in `rook-ceph` and `nut-system` skip Kyverno admission.** `config.matchConditions` makes the API server skip the `ClusterPolicy` webhooks for them, so power-cut recovery can start the Ceph pods and the shutdown orchestrator before Kyverno is up. No `ClusterPolicy` applies to those Pods at admission, as long as new policies keep the skip (next bullet).
- **New Pod policies must keep that skip.** A `ClusterPolicy` that sets its own `webhookConfiguration.matchConditions` replaces it for its webhook, so add the same condition to that list. The CEL policy kinds (such as `ValidatingPolicy`) build their own webhooks; give a Pod-matching one a `matchConstraints.namespaceSelector` that excludes both namespaces.
- **`crdWatcher: true`** is what lets policies match CRD kinds such as `HelmRelease`; without it the webhook never registers them and CRD-targeted policies silently do nothing.
- **Validate rules that match `Pod` set `operations: [CREATE, UPDATE]`.** With no `operations`, Kyverno also registers pod `DELETE` on its fail-closed webhook, and once the admission controller is gone (node drain, UPS shutdown) the kubelet's final pod delete is refused and pods stay `Terminating`.
- **Cleanup controller RBAC**: `cleanupController.rbac.clusterRole.extraResources` grants pod `delete`. The chart does not, and `DeletingPolicy` objects that target pods (the agent-platform pod cleanup) fail without it.

## Troubleshooting

1. **`admission webhook "validate-policy.kyverno.svc" denied the request` when changing a policy**
   - **Cause**: Some policy fields are immutable (for example generate rule targets).
   - **Fix**: Delete the ClusterPolicy and let Flux recreate it from Git.

## References

- [Kyverno documentation](https://kyverno.io/docs/)
