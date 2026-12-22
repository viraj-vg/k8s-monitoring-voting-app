# Voting App on Kubernetes with Argo CD and Monitoring

A practice project to learn **Kubernetes**, **Argo CD (GitOps)** and **Monitoring** on a local kubeadm cluster.

> **Credit:** The application code and Dockerfiles are NOT mine.
> They come from [dockersamples/example-voting-app](https://github.com/dockersamples/example-voting-app).
> My work is the `kubernetes/` folder, the Argo CD setup and the monitoring setup.

---

## What I did

- Deployed the voting app on a local **kubeadm** cluster
- Wrote the Kubernetes YAML files myself: Namespace, Deployments, Services, PV and PVC
- Used **Argo CD** to deploy from Git (GitOps)
- Installed **Prometheus, Alertmanager, Grafana and Node Exporter** with the `kube-prometheus-stack` Helm chart

---

## Architecture

```
User -> vote (Python) -> redis -> worker (.NET) -> db (Postgres) <- result (Node.js) <- User
```

| Part | Job | Service name | Port |
|---|---|---|---|
| vote | page to vote cat or dog | `<VOTE_SERVICE>` | 5000 |
| redis | holds new votes for a short time | `redis` | 6379 |
| worker | moves votes from redis to db | none | none |
| db | Postgres, saves the votes | `db` | 5432 |
| result | page to see the result | `<RESULT_SERVICE>` | 5001 |

> The Service names `redis` and `db` must stay exactly like this.
> The app code connects to these host names.

---

## Screenshots

| Vote | Result |
|---|---|
| ![vote](screenshots/vote.png) | ![result](screenshots/result.png) |

| Argo CD | Grafana: CPU | Grafana: voting-app pods |
|---|---|---|
| ![argocd](screenshots/argocd.png) | ![cpu](screenshots/grafana-cpu.png) | ![pods](screenshots/grafana-voting-app-pods.png) |

---

## Repo structure

```
.
├── kubernetes/        # my Kubernetes YAML files
├── monitoring/        # Helm values file for monitoring
├── vote/              # app code (from Docker samples)
├── result/            # app code (from Docker samples)
├── worker/            # app code (from Docker samples)
├── seed-data/         # from Docker samples
├── healthchecks/      # from Docker samples
├── docker-compose.yml # run the app locally with Docker
└── screenshots/
```

---

## Prerequisites

- A working Kubernetes cluster (I used kubeadm)
- `kubectl` and `helm` installed
- Internet access from the nodes to pull images

Check:

```bash
kubectl get nodes
helm version
```

All nodes must be `Ready`.

---

## 1. Run with Docker Compose first (optional)

```bash
docker compose up --build
```

- Vote page: http://localhost:8080
- Result page: http://localhost:8081

Stop it with `docker compose down`.

---

## 2. Deploy the app on Kubernetes

Clone the repo:

```bash
git clone https://github.com/viraj-vg/k8s-monitoring-voting-app.git
cd k8s-monitoring-voting-app
```

Create the namespace:

```bash
kubectl create namespace voting-app
```

Apply the YAML files:

```bash
kubectl apply -f kubernetes/
```

Check:

```bash
kubectl get pv
kubectl get pvc -n voting-app
kubectl get pods -n voting-app
kubectl get svc -n voting-app
kubectl get endpoints -n voting-app
```

You should see:
- PV and PVC status is `Bound`
- All pods are `Running`
- Every Service has a pod IP in `endpoints`

Open the app with port-forward:

```bash
kubectl port-forward -n voting-app svc/<VOTE_SERVICE> 8080:5000
kubectl port-forward -n voting-app svc/<RESULT_SERVICE> 8081:5001
```

- Vote: http://localhost:8080
- Result: http://localhost:8081

If your server is a different machine add `--address 0.0.0.0` and open `http://<SERVER_IP>:8080`.

---

## 3. Deploy with Argo CD (GitOps)

Install Argo CD:

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl get pods -n argocd
```

Get the admin password:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
```

Open the Argo CD page:

```bash
kubectl port-forward -n argocd svc/argocd-server 8443:443
```

Open https://localhost:8443 and log in with user `admin`.

Create the app in the UI with these settings:

| Setting | Value |
|---|---|
| Repo URL | `https://github.com/viraj-vg/k8s-monitoring-voting-app.git` |
| Revision | `main` |
| Path | `kubernetes` |
| Cluster | `https://kubernetes.default.svc` |
| Namespace | `voting-app` |
| Sync options | Auto-Create Namespace |

Click **Sync**. The app must become `Healthy` and `Synced`.

---

## 4. Install monitoring (Prometheus, Alertmanager, Grafana, Node Exporter)

Add the Helm repo:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
```

Create the namespace and the Grafana password.
The password is not saved in Git.

```bash
kubectl create namespace monitoring
kubectl create secret generic grafana-admin -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password='<STRONG_PASSWORD>'
```

Install the chart:

```bash
helm install monitoring prometheus-community/kube-prometheus-stack \
  --version 93.6.1 \
  --namespace monitoring \
  -f monitoring/monitoring-values.yml \
  --timeout 10m
```

If the install fails with a timeout (slow network), download the chart first:

```bash
helm pull prometheus-community/kube-prometheus-stack --version 93.6.1
helm install monitoring ./kube-prometheus-stack-93.6.1.tgz \
  --namespace monitoring \
  -f monitoring/monitoring-values.yml \
  --timeout 10m
```

Check:

```bash
kubectl get pods -n monitoring
```

All pods must be `Running`. There is one `node-exporter` pod for each node.

Open the dashboards (one terminal for each):

```bash
kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-alertmanager 9093:9093
```

| Tool | URL |
|---|---|
| Grafana | http://localhost:3000 (user `admin`) |
| Prometheus | http://localhost:9090/targets |
| Alertmanager | http://localhost:9093 |

Good Grafana dashboards to open:
- `Node Exporter / Nodes`
- `Kubernetes / Compute Resources / Namespace (Pods)` then pick `voting-app`

---

## Useful commands

```bash
# logs
kubectl logs deploy/worker -n voting-app
kubectl logs deploy/vote -n voting-app

# check DNS from inside a pod
kubectl exec -n voting-app deploy/vote -- getent hosts redis

# test redis
kubectl exec -n voting-app deploy/redis -- redis-cli ping

# check votes in the database
kubectl exec -n voting-app deploy/voting-db -- psql -U postgres -c "select vote, count(*) from votes group by vote;"

# check YAML before apply
kubectl apply -f kubernetes/ --dry-run=server
```

---

## Clean up

```bash
kubectl delete -f kubernetes/
helm uninstall monitoring -n monitoring
kubectl delete namespace monitoring voting-app
```

`helm uninstall` does not remove the CRDs. This is normal.
The Postgres data stays on the node in `/mnt/data/voting-db` because the PV uses `Retain`.

---

## Problems I faced and fixes

| Problem | Reason | Fix |
|---|---|---|
| Argo CD `RepeatedResourceWarning` | Services had no `metadata.name` | Added a name to every Service |
| `Error -3 connecting to redis:6379` | Service was named `redis-svc` | Renamed it to `redis` |
| PVC stayed `Pending` | kubeadm has no default StorageClass | Used a manual PV and `storageClassName: manual` |
| Service `type` error | `type` was under `ports` | Moved `type` under `spec` |
| Pod YAML error | `volumes` had wrong indentation | Put `volumes` at the same level as `containers` |
| Helm `context deadline exceeded` | Slow download of the big chart | Used `helm pull` then installed from the file with `--timeout 10m` |

---

## Notes

- The Postgres password is in plain text in the Deployment. This is only for learning.
  In a real project use a Kubernetes Secret.
- Storage uses `hostPath`. It saves data on one node only. This is fine for a single node practice.
- Alertmanager has no email or Slack setup yet.
- The Kubernetes control plane monitors (etcd, scheduler, controller-manager, kube-proxy) are turned off.
  kubeadm binds them to localhost so they would show as DOWN.

---

## Credit and license

- Application code and Dockerfiles: [dockersamples/example-voting-app](https://github.com/dockersamples/example-voting-app)
- See the `LICENSE` file in this repo.
