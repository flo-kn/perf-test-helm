#!/bin/bash
set -euo pipefail

# Add random startup delay (5-10 minutes) to ensure producers create topics first
# This prevents UNKNOWN_TOPIC_OR_PARTITION errors from race conditions
RANDOM_DELAY=$((300 + RANDOM % 300))
echo "Waiting ${RANDOM_DELAY} seconds before starting (consumer delay to allow topic creation)..."
sleep "$RANDOM_DELAY"

echo "========================================="
echo "Kafka Consumer Performance Test"
echo "Realistic Load Profile - Production Simulation"
echo "========================================="

# Randomly pick one of the active topics (matching producer distribution)
ACTIVE_TOPIC_INDEX=$((RANDOM % ACTIVE_TOPICS))
TOPIC_NAME="${BASE_TOPIC_NAME}-${ACTIVE_TOPIC_INDEX}"
BOOTSTRAP_SERVER="$BOOTSTRAP_SERVER_URL"
CONSUMER_GROUP="perf-test-consumer-$(hostname)"

# Determine category based on topic index (same logic as producer)
if [ "$ACTIVE_TOPIC_INDEX" -lt "$LARGE_COUNT" ]; then
  CATEGORY="LARGE"
elif [ "$ACTIVE_TOPIC_INDEX" -lt $((LARGE_COUNT + MEDIUM_COUNT)) ]; then
  CATEGORY="MEDIUM"
else
  CATEGORY="SMALL"
fi

echo "Consumer Configuration:"
echo "  Topic: $TOPIC_NAME (Index: $ACTIVE_TOPIC_INDEX)"
echo "  Category: $CATEGORY"
echo "  Consumer Group: $CONSUMER_GROUP (unique per pod)"
echo "  Bootstrap Server: $BOOTSTRAP_SERVER"
echo ""

# Verify topic exists
echo "Verifying topic exists..."
if ! /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server "$BOOTSTRAP_SERVER" \
  --command-config /etc/kafka-config/client.properties \
  --list | grep -q "^${TOPIC_NAME}$"; then
  echo "ERROR: Topic $TOPIC_NAME not found!"
  echo "Producers may not have started yet, or init job failed."
  exit 1
fi

echo "Topic found. Starting consumer test..."
echo "Note: Consumer will read all available messages from topic"
echo "========================================="

# Use timeout to prevent indefinite consumption
# Consume for maximum 30 minutes or until all messages are consumed
# shellcheck disable=SC2086
timeout 1800 /opt/kafka/bin/kafka-consumer-perf-test.sh \
  --topic "$TOPIC_NAME" \
  --messages "$CONSUMER_MESSAGES" \
  --bootstrap-server "$BOOTSTRAP_SERVER" \
  --group "$CONSUMER_GROUP" \
  --consumer.config /etc/kafka-config/client.properties \
  $CONSUMER_ADDITIONAL_PROPS || true

echo ""
echo "========================================="
echo "Consumer test completed!"
echo "Topic: $TOPIC_NAME"
echo "Category: $CATEGORY"
echo "========================================="
