#!/bin/bash
# Quick installation script for MongoDB Ops Manager on Kubernetes

set -e

NAMESPACE="mongodb-ops-manager"
APP_DB_TYPE="${1:-standalone}"  # standalone or replicaset

echo "Installing MongoDB Ops Manager on Kubernetes..."
echo "App DB Type: $APP_DB_TYPE"

# Create namespace
echo "Creating namespace..."
kubectl apply -f namespace.yaml

# Create App DB secret
echo "Creating App DB secret..."
echo "WARNING: Using default password. Please update app-db-secret.yaml with a secure password!"
kubectl apply -f app-db-secret.yaml

# Deploy App DB
if [ "$APP_DB_TYPE" == "replicaset" ]; then
    echo "Deploying App DB as Replica Set..."
    kubectl apply -f app-db-replicaset.yaml
    # Update ConfigMap for replica set
    kubectl patch configmap ops-manager-config -n $NAMESPACE --type merge -p '{"data":{"APPDB_HOST":"ops-manager-app-db/ops-manager-app-db-0.ops-manager-app-db:27017,ops-manager-app-db-1.ops-manager-app-db:27017,ops-manager-app-db-2.ops-manager-app-db:27017"}}' || true
else
    echo "Deploying App DB as Standalone..."
    kubectl apply -f app-db-standalone.yaml
fi

# Wait for App DB to be ready
echo "Waiting for App DB to be ready..."
kubectl wait --for=condition=ready pod -l app=ops-manager-app-db -n $NAMESPACE --timeout=300s || echo "App DB may still be initializing..."

# Create Ops Manager ConfigMap
echo "Creating Ops Manager ConfigMap..."
kubectl apply -f ops-manager-configmap.yaml

# Deploy Ops Manager
echo "Deploying Ops Manager..."
kubectl apply -f ops-manager-deployment.yaml

echo ""
echo "Installation started!"
echo ""
echo "To check status:"
echo "  kubectl get pods -n $NAMESPACE"
echo ""
echo "To view Ops Manager logs:"
echo "  kubectl logs -f deployment/ops-manager -n $NAMESPACE"
echo ""
echo "To access Ops Manager (port forward):"
echo "  kubectl port-forward svc/ops-manager 8080:8080 -n $NAMESPACE"
echo ""
echo "Then open: http://localhost:8080/account/register"
echo ""
echo "Note: Ops Manager may take several minutes to be ready."

