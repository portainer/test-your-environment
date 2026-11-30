# My environment check results

Paste the output of the scripts below and share it with your platform or
security team. Remove anything you consider sensitive (context names, engine
or cluster versions) before sharing it outside your organization.

To capture output without color codes:

```bash
NO_COLOR=1 bash docker/check-docker.sh > docker-results.txt 2>&1
NO_COLOR=1 bash kubernetes/check-kubernetes.sh > kubernetes-results.txt 2>&1
```

## Environment

| | |
|---|---|
| Date run | |
| Environment type (dev / staging / production / lab) | |
| Docker: engine version, rootful or rootless | |
| Docker: authorization layer in front of the API (if any) | |
| Kubernetes: distribution and version | |
| Kubernetes: CNI | |
| Kubernetes: admission control (Pod Security, Kyverno, Gatekeeper, ...) | |

## Docker results

```
(paste output of: bash docker/check-docker.sh)
```

## Kubernetes results

```
(paste output of: bash kubernetes/check-kubernetes.sh)
```

## Notes

- Anything that surprised you?
- Which `[EXPOSED]` results are expected for this environment, and which
  are not?
- What would you change first?
