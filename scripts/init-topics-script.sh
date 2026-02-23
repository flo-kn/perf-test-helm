#!/bin/bash
set -euo pipefail

echo "========================================="
echo "Kafka Topic Initialization Job"
echo "========================================="
echo "Creating $TOTAL_TOPICS topics for realistic load simulation"
echo "Topics 0-$((ACTIVE_TOPICS - 1)): Will receive traffic"
echo "Topics $ACTIVE_TOPICS-$((TOTAL_TOPICS - 1)): Will remain idle (realistic)"
echo ""

echo "Configuration:"
echo "  Bootstrap Server: $BOOTSTRAP_SERVER_URL"
echo "  Base Topic Name: $BASE_TOPIC_NAME"
echo "  Partitions: $TOPIC_PARTITIONS"
echo "  Replication Factor: $TOPIC_REPLICATION_FACTOR"
echo ""

CREATED=0
SKIPPED=0
FAILED=0

for i in $(seq 0 $((TOTAL_TOPICS - 1))); do
  TOPIC_NAME="${BASE_TOPIC_NAME}-${i}"

  # Check if topic already exists
  if /opt/kafka/bin/kafka-topics.sh \
    --bootstrap-server "$BOOTSTRAP_SERVER_URL" \
    --command-config /etc/kafka-config/client.properties \
    --list | grep -q "^${TOPIC_NAME}$"; then

    echo "[$((i+1))/$TOTAL_TOPICS] Topic $TOPIC_NAME already exists, skipping..."
    SKIPPED=$((SKIPPED + 1))
  else
    echo "[$((i+1))/$TOTAL_TOPICS] Creating topic: $TOPIC_NAME"

    if /opt/kafka/bin/kafka-topics.sh \
      --bootstrap-server "$BOOTSTRAP_SERVER_URL" \
      --command-config /etc/kafka-config/client.properties \
      --create \
      --topic "$TOPIC_NAME" \
      --partitions "$TOPIC_PARTITIONS" \
      --replication-factor "$TOPIC_REPLICATION_FACTOR" \
      --if-not-exists > /dev/null 2>&1; then

      CREATED=$((CREATED + 1))
    else
      echo "  ERROR: Failed to create topic $TOPIC_NAME"
      FAILED=$((FAILED + 1))
    fi
  fi

  # Brief pause to avoid overwhelming the broker
  if [ $((i % 10)) -eq 9 ]; then
    sleep 1
  fi
done

echo ""
echo "========================================="
echo "Topic Creation Summary"
echo "========================================="
echo "Created: $CREATED topics"
echo "Skipped (already exist): $SKIPPED topics"
echo "Failed: $FAILED topics"
echo "Total: $TOTAL_TOPICS topics"
echo ""

if [ "$FAILED" -gt 0 ]; then
  echo "WARNING: Some topics failed to create!"
  exit 1
fi

echo "Topic initialization completed successfully!"
echo "Performance tests can now begin..."
