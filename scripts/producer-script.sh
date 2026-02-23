#!/bin/bash
set -euo pipefail

# Add random startup delay (0-5 minutes) for realistic load distribution
RANDOM_DELAY=$((RANDOM % 300))
echo "Waiting ${RANDOM_DELAY} seconds before starting (realistic kafka client startup simulation)..."
sleep "$RANDOM_DELAY"

echo "========================================="
echo "Kafka Producer Performance Test"
echo "Realistic Load Profile - Production Simulation"
echo "========================================="

# Randomly pick one of the active topics
ACTIVE_TOPIC_INDEX=$((RANDOM % ACTIVE_TOPICS))
TOPIC_NAME="${BASE_TOPIC_NAME}-${ACTIVE_TOPIC_INDEX}"
BOOTSTRAP_SERVER="$BOOTSTRAP_SERVER_URL"

# Determine category and parameters based on topic index
# E.g. Large: 0-2, Medium: 3-10, Small: 11-20
if [ "$ACTIVE_TOPIC_INDEX" -lt "$LARGE_COUNT" ]; then
  # eg. Large topic category (0-2)
  CATEGORY="LARGE"
  MSG_SIZE_MIN=$LARGE_MSG_SIZE_MIN
  MSG_SIZE_MAX=$LARGE_MSG_SIZE_MAX
  MSG_SIZE_RANGE=$((MSG_SIZE_MAX - MSG_SIZE_MIN))
  MSG_SIZE=$((MSG_SIZE_MIN + RANDOM % MSG_SIZE_RANGE + 1))

  # Convert from scientific notation if needed
  NUM_RECORDS_MIN=$(printf "%.0f" "$LARGE_RECORDS_MIN")
  NUM_RECORDS_MAX=$(printf "%.0f" "$LARGE_RECORDS_MAX")
  NUM_RECORDS_RANGE=$((NUM_RECORDS_MAX - NUM_RECORDS_MIN))
  # Use smaller random range for large numbers
  RAND_PERCENT=$((RANDOM % 100))
  NUM_RECORDS=$((NUM_RECORDS_MIN + NUM_RECORDS_RANGE * RAND_PERCENT / 100))

  THROUGHPUT=$LARGE_THROUGHPUT
elif [ "$ACTIVE_TOPIC_INDEX" -lt $((LARGE_COUNT + MEDIUM_COUNT)) ]; then
  # Medium topic category (3-10)
  CATEGORY="MEDIUM"
  MSG_SIZE_MIN=$MEDIUM_MSG_SIZE_MIN
  MSG_SIZE_MAX=$MEDIUM_MSG_SIZE_MAX
  MSG_SIZE_RANGE=$((MSG_SIZE_MAX - MSG_SIZE_MIN))
  MSG_SIZE=$((MSG_SIZE_MIN + RANDOM % MSG_SIZE_RANGE + 1))

  # Convert from scientific notation if needed
  NUM_RECORDS_MIN=$(printf "%.0f" "$MEDIUM_RECORDS_MIN")
  NUM_RECORDS_MAX=$(printf "%.0f" "$MEDIUM_RECORDS_MAX")
  NUM_RECORDS_RANGE=$((NUM_RECORDS_MAX - NUM_RECORDS_MIN))
  # Use smaller random range for large numbers
  RAND_PERCENT=$((RANDOM % 100))
  NUM_RECORDS=$((NUM_RECORDS_MIN + NUM_RECORDS_RANGE * RAND_PERCENT / 100))

  THROUGHPUT=$MEDIUM_THROUGHPUT
else
  # Small topic category (11-20)
  CATEGORY="SMALL"
  MSG_SIZE_MIN=$SMALL_MSG_SIZE_MIN
  MSG_SIZE_MAX=$SMALL_MSG_SIZE_MAX
  MSG_SIZE_RANGE=$((MSG_SIZE_MAX - MSG_SIZE_MIN))
  MSG_SIZE=$((MSG_SIZE_MIN + RANDOM % MSG_SIZE_RANGE + 1))

  # Convert from scientific notation if needed
  NUM_RECORDS_MIN=$(printf "%.0f" "$SMALL_RECORDS_MIN")
  NUM_RECORDS_MAX=$(printf "%.0f" "$SMALL_RECORDS_MAX")
  NUM_RECORDS_RANGE=$((NUM_RECORDS_MAX - NUM_RECORDS_MIN))
  # Use smaller random range for large numbers
  RAND_PERCENT=$((RANDOM % 100))
  NUM_RECORDS=$((NUM_RECORDS_MIN + NUM_RECORDS_RANGE * RAND_PERCENT / 100))

  THROUGHPUT=$SMALL_THROUGHPUT
fi

# Validate calculations
if [ -z "$NUM_RECORDS" ] || [ "$NUM_RECORDS" -le 0 ]; then
  echo "ERROR: NUM_RECORDS calculation failed: $NUM_RECORDS"
  echo "MIN=$NUM_RECORDS_MIN, MAX=$NUM_RECORDS_MAX, RANGE=$NUM_RECORDS_RANGE, PERCENT=$RAND_PERCENT"
  exit 1
fi

if [ -z "$MSG_SIZE" ] || [ "$MSG_SIZE" -le 0 ]; then
  echo "ERROR: MSG_SIZE calculation failed: $MSG_SIZE"
  exit 1
fi

# Calculate expected duration
DURATION_SEC=$((NUM_RECORDS / THROUGHPUT))
DURATION_MIN=$((DURATION_SEC / 60))

echo "Producer Configuration:"
echo "  Topic: $TOPIC_NAME (Index: $ACTIVE_TOPIC_INDEX)"
echo "  Category: $CATEGORY"
echo "  Message Size: $MSG_SIZE bytes"
echo "  Number of Records: $NUM_RECORDS"
echo "  Throughput: $THROUGHPUT msgs/sec"
echo "  Expected Duration: ~${DURATION_MIN} minutes"
echo "  Bootstrap Server: $BOOTSTRAP_SERVER"
echo ""

# Topic should already exist from init job, but verify
echo "Verifying topic exists..."
if ! /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server "$BOOTSTRAP_SERVER" \
  --command-config /etc/kafka-config/client.properties \
  --list | grep -q "^${TOPIC_NAME}$"; then
  echo "WARNING: Topic $TOPIC_NAME not found! Init job may have failed."
  echo "Attempting to create topic..."
  /opt/kafka/bin/kafka-topics.sh \
    --bootstrap-server "$BOOTSTRAP_SERVER" \
    --command-config /etc/kafka-config/client.properties \
    --create \
    --topic "$TOPIC_NAME" \
    --partitions "$TOPIC_PARTITIONS" \
    --replication-factor "$TOPIC_REPLICATION_FACTOR" \
    --if-not-exists
fi

echo "Starting producer test..."
echo "========================================="

# Build optional producer props
PRODUCER_PROPS="bootstrap.servers=$BOOTSTRAP_SERVER"
[ -n "${PRODUCER_ACKS:-}" ] && PRODUCER_PROPS="$PRODUCER_PROPS acks=$PRODUCER_ACKS"
[ -n "${PRODUCER_LINGER_MS:-}" ] && PRODUCER_PROPS="$PRODUCER_PROPS linger.ms=$PRODUCER_LINGER_MS"
[ -n "${PRODUCER_BATCH_SIZE:-}" ] && PRODUCER_PROPS="$PRODUCER_PROPS batch.size=$PRODUCER_BATCH_SIZE"

# shellcheck disable=SC2086
/opt/kafka/bin/kafka-producer-perf-test.sh \
  --topic "$TOPIC_NAME" \
  --num-records "$NUM_RECORDS" \
  --record-size "$MSG_SIZE" \
  --throughput "$THROUGHPUT" \
  --producer-props $PRODUCER_PROPS \
  --producer.config /etc/kafka-config/client.properties

echo ""
echo "========================================="
echo "Performance test completed successfully!"
echo "Topic: $TOPIC_NAME"
echo "Category: $CATEGORY"
echo "Records Produced: $NUM_RECORDS"
echo "========================================="
