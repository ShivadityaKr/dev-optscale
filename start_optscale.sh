#!/bin/bash

# OptScale Quick Start Script (WSL2 Optimized)
# This script starts OptScale services with reduced resource usage

set -e

echo "🚀 Starting OptScale Local Deployment (WSL2 Optimized)..."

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

# Check if running as root
if [ "$EUID" -eq 0 ]; then
    print_error "Please do not run this script as root"
    exit 1
fi

# Navigate to project directory
cd /home/shiva_123/optscale

print_status "Checking system prerequisites..."

# Clean up any existing deployments first
print_status "Cleaning up existing deployments..."
kubectl delete namespace optscale-demo --ignore-not-found=true || true
kubectl delete statefulsets --all --ignore-not-found=true || true
kubectl delete deployments --all --ignore-not-found=true || true
kubectl delete pods --all --ignore-not-found=true || true
pkill -f "kubectl port-forward" || true

# Wait for cleanup
sleep 10

# Disable swap
print_status "Disabling swap..."
sudo swapoff -a

# Free up memory
print_status "Optimizing system resources..."
sudo sync
echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null

# Restart services
print_status "Restarting containerd and kubelet..."
sudo systemctl restart containerd
sudo systemctl restart kubelet

# Wait for services to start
sleep 10

# Check if Kubernetes cluster is running
print_status "Checking Kubernetes cluster status..."
if ! kubectl get nodes >/dev/null 2>&1; then
    print_warning "Kubernetes cluster is not running. Reinitializing..."
    
    # Reset and reinitialize cluster
    sudo kubeadm reset --force
    sudo kubeadm init --pod-network-cidr=10.244.0.0/16
    
    # Configure kubectl
    sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
    sudo chown $(id -u):$(id -g) $HOME/.kube/config
    
    # Install Flannel
    kubectl apply -f https://raw.githubusercontent.com/flannel-io/flannel/master/Documentation/kube-flannel.yml
    
    # Remove taints to allow scheduling on control plane
    kubectl taint node $(hostname) node-role.kubernetes.io/control-plane:NoSchedule- || true
    
    print_status "Kubernetes cluster initialized"
else
    print_status "Kubernetes cluster is running"
    # Remove taints to allow scheduling on control plane
    kubectl taint node $(hostname) node-role.kubernetes.io/control-plane:NoSchedule- || true
fi

# Wait for cluster to be ready
print_status "Waiting for cluster to be ready..."
kubectl wait --for=condition=Ready nodes --all --timeout=120s

# Navigate to deployment directory
cd optscale-deploy

# Activate virtual environment
print_status "Activating virtual environment..."
source .venv/bin/activate

# Create lightweight demo config for WSL2
print_status "Creating WSL2-optimized demo configuration..."
cat > overlay/demo_config.yml << 'EOF'
# WSL2-optimized configuration for OptScale
secrets:
  cluster: fc83d31-461d-44c5-b4d5-41a32d6c36a1

# Reduce resource usage for WSL2
resources:
  limits:
    memory: "512Mi"
    cpu: "500m"
  requests:
    memory: "256Mi"
    cpu: "100m"

# Disable resource-intensive services for demo
disable_services:
  - "thanos-receive"
  - "thanos-storegateway"
  - "thanos-compactor"
  - "grafana"
  - "influxdb"
  - "clickhouse"

# Use minimal replicas
replicas:
  resource_discovery_worker: 1
  insider_worker: 1

# Fix port configuration for NodePort services
elk:
  service:
    logstash_tcp_port: 30001
    logstash_udp_port: 30001

# Demo mode - no cloud service credentials needed
service_credentials: {}
EOF

# Create TLS certificate if it doesn't exist
if ! kubectl get secret defaultcert >/dev/null 2>&1; then
    print_status "Creating TLS certificate..."
    openssl req -x509 -newkey rsa:4096 -keyout /tmp/tls.key -out /tmp/tls.crt -days 365 -nodes -subj "/CN=localhost"
    kubectl create secret tls defaultcert --key=/tmp/tls.key --cert=/tmp/tls.crt
fi

# Deploy OptScale with reduced components
print_status "Deploying OptScale (minimal components for WSL2)..."
python runkube.py optscale-demo local --no-pull --overlay demo_config.yml

# Wait for core services to be ready
print_status "Waiting for core services to start..."
sleep 60

# Check if critical services are running
print_status "Checking core service status..."
kubectl get pods | grep -E "(restapi|ngui|auth)" || true

# Wait for web service to be ready
print_status "Waiting for web service..."
kubectl wait --for=condition=Ready pod -l app=ngui --timeout=300s || true

# Set up port forwarding
print_status "Setting up port forwarding..."
# Kill any existing port forwarding
pkill -f "kubectl port-forward" || true

# Wait for ngui service to exist
kubectl wait --for=condition=Ready pod -l app=ngui --timeout=180s || true

# Start port forwarding in background
if kubectl get service ngui >/dev/null 2>&1; then
    kubectl port-forward service/ngui 8080:80 &
    PORT_FORWARD_PID=$!
    
    # Wait for port forwarding to start
    sleep 10
    
    # Check if port forwarding is working
    if netstat -tlnp 2>/dev/null | grep -q ":8080"; then
        print_status "✅ OptScale is now running!"
        echo ""
        echo "🌐 Access URLs:"
        echo "   Web Interface: http://localhost:8080"
        echo "   API: http://localhost:8080/api/v2"
        echo ""
        echo "📊 Useful commands:"
        echo "   Check pods: kubectl get pods"
        echo "   View logs: kubectl logs -l app=ngui"
        echo "   Stop: ./stop_optscale.sh"
        echo ""
        echo "💡 Note: This is a minimal deployment optimized for WSL2"
        echo "   Some features may not be available to reduce resource usage"
    else
        print_warning "Port forwarding may not be ready yet."
        echo "Try running: kubectl port-forward service/ngui 8080:80"
    fi
else
    print_error "NGUI service not found. Checking deployment status..."
    kubectl get pods
    kubectl get services
    echo ""
    echo "🔧 Troubleshooting:"
    echo "   1. Check pod status: kubectl get pods"
    echo "   2. Check logs: kubectl logs -l app=ngui"
    echo "   3. Try manual port forward: kubectl port-forward service/ngui 8080:80"
fi
