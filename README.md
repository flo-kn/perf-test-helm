# Kafka Helm Cooker

<p align="center">
  <img src="icon-transparent.png" width="256" alt="Kafka Helm Cooker icon" />
</p>

A Kafka Performance Test & Debug Container Helm Chart.


This Helm chart deploys a Kafka performance testing and debugging container with SCRAM-SHA-512 authentication over TLS (SASL_SSL).

## Overview

The Helm Cooker serves two purposes:

1. **Performance Test**: Runs load tests against Kafka clusters to simulate realistic workloads with multiple topics of varying sizes
2. **Debug Container**: In addition, it provides a containerized environment with Kafka CLI tools for troubleshooting connections, testing configurations, and validating authentication mechanisms

## Motivation

If you just freshly installed and setup communication to your Kafka Cluster with default settings the Kafka Helm Cooker can you help you to define your expected workload (number of Kafka clients, topics, etc.) and run it against you cluster to identify configuration or resource bottlenecks.
No reason to re-invent the wheel, while there is already set benchmarking suites and perf test tools for Kafka such as [OpenMessaging Benchmark (OMB)](https://github.com/openmessaging/openmessaging-benchmark) or Apache JMeter for detailed Client-End-To-End Analysis, this one makes use of the build in `kafka-console-consumer/producer-perf-test` scripts focuses on simple simulation of a client fleet working with the cluster.


## Features

- SCRAM-SHA-512 authentication support
- Configurable truststore for SSL/TLS connections
- Two modes:
  - `debug`: Interactive container for manual Kafka CLI operations
  - `perftest`: Automated performance testing with configurable workloads
- Realistic load simulation with multiple topic categories (small, medium, large messages)
- Kubernetes Job-based execution for performance tests

## Prerequisites

- Kafka cluster with SCRAM-SHA-512 authentication
- Valid SCRAM credentials (username and password)
- A SSL truststore file (JKS format) if using TLS
- Kubernetes cluster access

## Dependencies:
- [Shellcheck](https://github.com/koalaman/shellcheck). Install via `brew install shellcheck` 
- Helm Unittest installed
- Helm 3.x installed
- kubectl installed

## Quick Start

### 1. Create Truststore Secret

If your Kafka cluster uses TLS, create a truststore secret:

```bash
./scripts/create-truststore-secret.sh <namespace> ./kafka-truststore.jks kafka-truststore
```

The script will:
- Validate the truststore file exists
- Create a Kubernetes secret with the truststore
- Provide the Helm install command

### 2. Configure Values

Edit `values.yaml` or provide values via command line:

**Minimal Configuration:**
```yaml
namespace: "kafka-test"

kafka:
  scram:
    enabled: true
    bootstrapServer: "kafka-broker:9093"
    username: "kafka-user"

truststore:
  enabled: true
  secretName: "kafka-truststore"

container:
  mode: "debug"  # or "perftest"
```

### 3. Install the Chart

Clone the repo and run helm install with the according params filled in.

Note: It's recommended to inject secrets via `--set` using environment variables instead of hard-coding them in files:

For debug mode:
```bash
helm install kafka-debug . -n <namespace> \
  -f values-test.yaml \
  --set kafka.scram.password="$KAFKA_PASSWORD" \
  --set truststore.password="$TRUSTSTORE_PASSWORD" \
  --set container.mode=debug
```

For performance test mode:
```bash
helm install kafka-perf . -n <namespace> \
  -f values-test.yaml \
  --set kafka.scram.password="$KAFKA_PASSWORD" \
  --set truststore.password="$TRUSTSTORE_PASSWORD" \
  --set container.mode=perftest
```

> **Tip:** Export the variables in your shell before running helm:
> ```bash
> export KAFKA_PASSWORD="your-scram-password"
> export TRUSTSTORE_PASSWORD="changeit"
> ```

## Usage

### Debug Mode

Access the container:
```bash
kubectl exec -it -n <namespace> deployment/kafka-helm-cooker -- /bin/bash
```

List topics:
```bash
/opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server $BOOTSTRAP_SERVER \
  --list \
  --command-config /etc/kafka-config/client.properties
```

Create a topic:
```bash
/opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server $BOOTSTRAP_SERVER \
  --create \
  --topic test-topic \
  --partitions 3 \
  --replication-factor 3 \
  --command-config /etc/kafka-config/client.properties
```

Produce messages:
```bash
/opt/kafka/bin/kafka-console-producer.sh \
  --bootstrap-server $BOOTSTRAP_SERVER \
  --topic test-topic \
  --producer.config /etc/kafka-config/client.properties
```

Consume messages:
```bash
/opt/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server $BOOTSTRAP_SERVER \
  --topic test-topic \
  --from-beginning \
  --consumer.config /etc/kafka-config/client.properties
```

### Performance Test Mode

When deployed in `perftest` mode, the chart automatically:

1. Creates a configurable number of topics (default: 50 total, 21 active)
2. Distributes topics into categories (large, medium, small) based on message sizes
3. Runs producer jobs with randomized startup delays (0-5 minutes)
4. Runs consumer jobs with randomized startup delays (5-10 minutes)

Monitor the tests:
```bash
# View init job logs (topic creation)
kubectl logs -n <namespace> -l job-type=init-topics

# View producer logs
kubectl logs -n <namespace> -l job-type=perftest-producer --all-containers=true

# View consumer logs
kubectl logs -n <namespace> -l job-type=perftest-consumer --all-containers=true

# Check job status
kubectl get jobs -n <namespace>
```

### Configuration Options

Key configuration parameters in `values.yaml`:

```yaml
# Kafka connection (password injected via --set at install time)
kafka:
  scram:
    bootstrapServer: "kafka-broker:9093"
    username: "user"

# Performance test settings
perfTest:
  producerReplicas: 8      # Number of producer jobs
  consumerReplicas: 8      # Number of consumer jobs
  totalTopics: 50          # Total topics to create
  activeTopics: 21         # Topics with traffic
  baseTopicName: "perf-test-topic"
  
  # Topic categories
  topicCategories:
    large:
      count: 3
      messageSize: [10000, 100000]  # 10KB - 100KB
      throughput: 500
    medium:
      count: 8
      messageSize: [1000, 30000]    # 1KB - 30KB
      throughput: 3000
    small:
      count: 10
      messageSize: [100, 6000]      # 100B - 6KB
      throughput: 6000

# Resource limits
container:
  resources:
    limits:
      cpu: "800m"
      memory: "2G"
    requests:
      cpu: "400m"
      memory: "2G"
```

## Advanced Configuration Tips

### Iterate on Configurations Quickly

Instead of redeploying the Helm chart for each config change, you can create a new client.properties file inside the running container:

```bash
cat > /tmp/client.properties << EOF
security.protocol=SASL_SSL
sasl.mechanism=SCRAM-SHA-512
sasl.jaas.config=org.apache.kafka.common.security.scram.ScramLoginModule required username='$SASL_USERNAME' password='$SASL_PASSWORD';
ssl.truststore.location=/etc/kafka-config/truststore/kafka-truststore.jks
ssl.truststore.password=$TRUSTSTORE_PASSWORD
EOF
```

Then use it:
```bash
/opt/kafka/bin/kafka-topics.sh --bootstrap-server $BOOTSTRAP_SERVER --list --command-config /tmp/client.properties
```

### Using PLAINTEXT for Internal Testing

When testing from inside the Kubernetes cluster, you can bypass TLS for faster iterations:

```bash
BOOTSTRAP_SERVER=kafka-broker.kafka-namespace.svc.cluster.local:9092

cat > /tmp/client.properties << EOF
security.protocol=SASL_PLAINTEXT
sasl.mechanism=SCRAM-SHA-512
sasl.jaas.config=org.apache.kafka.common.security.scram.ScramLoginModule required username='$SASL_USERNAME' password='$SASL_PASSWORD';
EOF
```

## Cleanup

> **Note:** `helm uninstall` only takes the release name — do **NOT** include the chart path (`.`).

```bash
# If you installed as kafka-debug:
helm uninstall kafka-debug -n <namespace>

# If you installed as kafka-perf:
helm uninstall kafka-perf -n <namespace>

# To find your release name if unsure:
helm list -n <namespace>
```

Delete the truststore secret:
```bash
kubectl delete secret kafka-truststore -n <namespace>
```

## Security Considerations

- **Never commit secrets**: Pass credentials at install time via `--set` using environment variables (see [Install the Chart](#3-install-the-chart)). Override files (`values-test*.yaml`) are git-ignored.
- **Truststore password**: Should be stored in a secret manager (e.g., HashiCorp Vault)
- **SCRAM credentials**: Should be rotated regularly
- **Temporary deployment**: Only deploy for the duration of testing/debugging
- **Network policies**: Consider restricting network access to the debug container
- **RBAC**: Ensure proper role-based access control for the namespace

## Troubleshooting

### Connection Issues

1. Verify bootstrap server is reachable:
   ```bash
   nc -zv <kafka-host> <kafka-port>
   ```

2. Check certificate validity:
   ```bash
   keytool -list -v -keystore /etc/kafka-config/truststore/kafka-truststore.jks
   ```

3. Test authentication:
   ```bash
   /opt/kafka/bin/kafka-broker-api-versions.sh \
     --bootstrap-server $BOOTSTRAP_SERVER \
     --command-config /etc/kafka-config/client.properties
   ```

### "Release not loaded: release: not found"

This usually means one of:
1. **Extra `.` in the command** — `helm uninstall` does not take a chart path.
   Wrong: `helm uninstall my-release -n my-ns .`
   Right: `helm uninstall my-release -n my-ns`
2. **Wrong release name** — check with `helm list -n <namespace>`
3. **Wrong namespace** — the release only exists in the namespace it was installed in

### Performance Test Issues

1. Check if topics were created:
   ```bash
   kubectl logs -n <namespace> -l job-type=init-topics
   ```

2. Verify producer/consumer jobs started:
   ```bash
   kubectl get jobs -n <namespace>
   kubectl get pods -n <namespace>
   ```

3. Check for errors in job logs:
   ```bash
   kubectl logs -n <namespace> -l job-type=perftest-producer --tail=50
   ```
