#!/bin/bash

# OptScale Stop Script
# This script stops OptScale services and cleans up

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

echo "🛑 Stopping OptScale Local Deployment..."

# Stop port forwarding
print_status "Stopping port forwarding..."
pkill -f "kubectl port-forward" || true

# Stop OptScale deployment
print_status "Stopping OptScale deployment..."
kubectl delete namespace optscale-demo || true

# Wait for cleanup
sleep 10

print_status "✅ OptScale stopped successfully!"

echo ""
echo "🔄 To start again: ./start_optscale.sh"
echo "🧹 To reset everything: sudo kubeadm reset --force"
