# MongoDB Ops Manager on Kubernetes

This directory contains Kubernetes manifests for deploying MongoDB Ops Manager on Kubernetes, based on the `tomodo` Docker-based implementation.

## Overview

The Kubernetes deployment consists of:

1. **App DB (MongoDB)**: The database used by Ops Manager to store its data
   - Standalone instance (single node)
   - Replica set (3 nodes) - recommended for production

2. **Ops Manager**: The main Ops Manager application
   - Deployment with persistent storage
   - Service exposed on port 8080 (HTTP) and 8443 (HTTPS)

3. **Ops Manager Server**: Agent servers that can be used by Ops Manager to deploy MongoDB instances
   - Deployment with configurable replica count
   - Requires Ops Manager Project ID and API Key

## Prerequisites

- Kubernetes cluster (v1.19+)
- `kubectl` configured to access your cluster
- Sufficient resources:
  - App DB: ~2GB RAM, 1 CPU per replica
  - Ops Manager: ~4GB RAM, 2 CPUs
  - Ops Manager Server: ~512MB RAM, 0.5 CPU per replica
- Storage: Persistent volumes for App DB and Ops Manager data

## Installation

### Step 1: Create Namespace

```bash
kubectl apply -f namespace.yaml
```

### Step 2: Create App DB Secret

Edit `app-db-secret.yaml` and change the default password:

```bash
# Generate a secure password
openssl rand -base64 32

# Edit the secret file
vim app-db-secret.yaml
```

Apply the secret:

```bash
kubectl apply -f app-db-secret.yaml
```

### Step 3: Deploy App DB

Choose either standalone or replica set:

**For Standalone (Development/Testing):**
```bash
kubectl apply -f app-db-standalone.yaml
```

**For Replica Set (Production - Recommended):**
```bash
kubectl apply -f app-db-replicaset.yaml
```

Wait for the App DB to be ready:

```bash
kubectl wait --for=condition=ready pod -l app=ops-manager-app-db -n mongodb-ops-manager --timeout=300s
```

### Step 4: Update Ops Manager ConfigMap

Edit `ops-manager-configmap.yaml` based on your App DB setup:

**For Standalone:**
```yaml
APPDB_HOST: "ops-manager-app-db-0.ops-manager-app-db:27017"
```

**For Replica Set:**
```yaml
APPDB_HOST: "ops-manager-app-db/ops-manager-app-db-0.ops-manager-app-db:27017,ops-manager-app-db-1.ops-manager-app-db:27017,ops-manager-app-db-2.ops-manager-app-db:27017"
```

Apply the ConfigMap:

```bash
kubectl apply -f ops-manager-configmap.yaml
```

### Step 5: Deploy Ops Manager

```bash
kubectl apply -f ops-manager-deployment.yaml
```

Wait for Ops Manager to be ready (this may take several minutes):

```bash
kubectl wait --for=condition=ready pod -l app=ops-manager -n mongodb-ops-manager --timeout=600s
```

Check the logs to monitor startup:

```bash
kubectl logs -f deployment/ops-manager -n mongodb-ops-manager
```

### Step 6: Access Ops Manager

Get the service URL:

```bash
# For LoadBalancer
kubectl get svc ops-manager -n mongodb-ops-manager

# For NodePort (if using NodePort)
kubectl get svc ops-manager -n mongodb-ops-manager -o jsonpath='{.spec.ports[0].nodePort}'
# Access via: http://<node-ip>:<node-port>

# Port forward (for testing)
kubectl port-forward svc/ops-manager 8080:8080 -n mongodb-ops-manager
# Access via: http://localhost:8080
```

Open your browser and navigate to:
- Registration: `http://<ops-manager-url>/account/register`
- Login: `http://<ops-manager-url>/account/login`

### Step 7: Deploy Ops Manager Server (Optional)

After setting up Ops Manager and creating a project:

1. Get your Project ID from Ops Manager UI
2. Generate an Agent API Key (see [MongoDB Docs](https://www.mongodb.com/docs/ops-manager/current/tutorial/manage-agent-api-key/))

Edit `ops-manager-server-secret.yaml`:

```yaml
stringData:
  project-id: "YOUR_24_CHARACTER_PROJECT_ID"
  api-key: "YOUR_56_CHARACTER_API_KEY"
```

The ConfigMap and Secret are included in the deployment file. Update them if needed, then apply:

```bash
kubectl apply -f ops-manager-server-deployment.yaml
```

## Configuration

### App DB Configuration

- **Image**: `mongo:7.0` (change in StatefulSet)
- **Storage**: 10Gi per replica (adjust in `volumeClaimTemplates`)
- **Resources**: Adjust in StatefulSet spec

### Ops Manager Configuration

- **Image**: `ghcr.io/yuvalherziger/tomodo-mms:main`
- **Ports**: 8080 (HTTP), 8443 (HTTPS)
- **Storage**: 50Gi (adjust in PVC)
- **Resources**: Adjust in Deployment spec

### Ops Manager Server Configuration

- **Image**: `ghcr.io/yuvalherziger/tomodo-om-server:main`
- **Replicas**: Increase in Deployment spec for multiple servers
- **Port**: 27017 (default MongoDB port)

## Service Types

The default service types are:
- **App DB**: ClusterIP (internal only)
- **Ops Manager**: LoadBalancer (change to ClusterIP or NodePort if needed)
- **Ops Manager Server**: ClusterIP (internal only)

To change service types, edit the respective Service manifests.

## Troubleshooting

### App DB not initializing

Check the init job:

```bash
kubectl logs job/ops-manager-app-db-init -n mongodb-ops-manager
```

### Ops Manager not starting

Check logs:

```bash
kubectl logs deployment/ops-manager -n mongodb-ops-manager
```

Check if App DB is accessible:

```bash
kubectl exec -it ops-manager-app-db-0 -n mongodb-ops-manager -- mongosh --eval "rs.status()"
```

### Ops Manager Server not connecting

Verify the API key and project ID:

```bash
kubectl get secret ops-manager-server-secret -n mongodb-ops-manager -o jsonpath='{.data}' | base64 -d
```

Check logs:

```bash
kubectl logs deployment/ops-manager-server -n mongodb-ops-manager
```

## Uninstallation

To remove all resources:

```bash
kubectl delete namespace mongodb-ops-manager
```

**Warning**: This will delete all data. Make sure to backup before deletion.

## Production Considerations

1. **Use Replica Set for App DB**: Always use `app-db-replicaset.yaml` in production
2. **Secure Secrets**: Use Kubernetes secrets management (e.g., Sealed Secrets, External Secrets Operator)
3. **Resource Limits**: Adjust based on your workload
4. **Storage**: Use appropriate storage classes for your environment
5. **Backup**: Implement regular backups of App DB and Ops Manager data
6. **Monitoring**: Add monitoring and alerting
7. **High Availability**: Consider multiple Ops Manager replicas with shared storage
8. **Network Policies**: Implement network policies for security
9. **TLS/SSL**: Configure TLS for Ops Manager in production
10. **Ingress**: Use Ingress controller instead of LoadBalancer for better control

## Differences from Docker Implementation

The Kubernetes manifests differ from the Docker implementation in:

1. **Networking**: Uses Kubernetes Services instead of Docker networks
2. **Storage**: Uses PersistentVolumeClaims instead of host mounts
3. **Configuration**: Uses ConfigMaps and Secrets instead of environment variables
4. **Scaling**: Uses StatefulSet for App DB to ensure stable network identities
5. **Health Checks**: Uses Kubernetes readiness and liveness probes

## References

- [MongoDB Ops Manager Documentation](https://www.mongodb.com/docs/ops-manager/)
- [tomodo GitHub Repository](https://github.com/yuvalherziger/tomodo)

