#!/bin/bash

# Script to create Kafka truststore secret for the debug container
# Usage: ./create-truststore-secret.sh [namespace] [truststore-path] [secret-name]

set -e

# Default values
NAMESPACE=${1:-"target-namespace"}
TRUSTSTORE_PATH=${2:-"./kafka-truststore.jks"}
SECRET_NAME=${3:-"kafka-truststore"}

echo "Creating Kafka truststore k8s secret..."
echo "Namespace: $NAMESPACE"
echo "Truststore path: $TRUSTSTORE_PATH"
echo "Secret name: $SECRET_NAME"

# Check if truststore file exists
if [ ! -f "$TRUSTSTORE_PATH" ]; then
    echo "Error: Truststore file not found at $TRUSTSTORE_PATH"
    echo "Please ensure you have created the truststore file first."
    exit 1
fi

# Create the secret
kubectl create secret generic "$SECRET_NAME" \
  --from-file=kafka-truststore.jks="$TRUSTSTORE_PATH" \
  -n "$NAMESPACE"

echo "Truststore secret '$SECRET_NAME' created successfully in namespace '$NAMESPACE'"
echo "You can now deploy the Helm chart with:"
echo "helm install kafka-helm-cooker ./kafka-helm-cooker -n $NAMESPACE" 