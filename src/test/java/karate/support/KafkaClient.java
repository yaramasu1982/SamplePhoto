package karate.support;

import com.intuit.karate.JsonUtils;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Properties;
import java.util.UUID;
import org.apache.kafka.clients.consumer.ConsumerRecord;
import org.apache.kafka.clients.consumer.KafkaConsumer;
import org.apache.kafka.clients.producer.KafkaProducer;
import org.apache.kafka.clients.producer.ProducerRecord;
import org.apache.kafka.clients.producer.RecordMetadata;
import org.apache.kafka.common.PartitionInfo;
import org.apache.kafka.common.TopicPartition;
import org.apache.kafka.common.header.Header;
import org.apache.kafka.common.serialization.ByteArrayDeserializer;
import org.apache.kafka.common.serialization.ByteArraySerializer;
import org.apache.kafka.common.serialization.StringDeserializer;
import org.apache.kafka.common.serialization.StringSerializer;

/**
 * Produces and consumes test messages. Created from a feature file with the {@code kafka} config:
 *
 * <pre>
 * * def KafkaClient = Java.type('karate.support.KafkaClient')
 * * def client = new KafkaClient(kafka)
 * * def listener = client.listen(kafka.topics.output, 'avro', kafka.schemas.output)
 * * client.send({ topic: kafka.topics.input, key: id, value: message, format: 'avro', schema: kafka.schemas.input })
 * * def record = listener.waitFor(id, kafka.consumeTimeoutMs)
 * </pre>
 *
 * Formats: "string", "json" or "avro" (plain Avro binary from an .avsc schema, see {@link AvroCodec}).
 */
public class KafkaClient implements AutoCloseable {

    private final Properties base;
    private KafkaProducer<String, byte[]> producer;

    public KafkaClient(Map<String, Object> kafkaConfig) {
        this.base = KafkaConfig.toProperties(kafkaConfig);
    }

    /**
     * Sends one message and waits for the broker to confirm it.
     * msg: topic, key, value, format (default "json"), schema (for avro), headers (map, optional).
     * Returns topic, partition and offset.
     */
    public synchronized Map<String, Object> send(Map<String, Object> msg) {
        String topic = required(msg, "topic");
        String format = msg.get("format") == null ? "json" : msg.get("format").toString();
        Object key = msg.get("key");
        byte[] value = encode(format, msg.get("value"), msg.get("schema"));
        ProducerRecord<String, byte[]> record =
                new ProducerRecord<>(topic, key == null ? null : key.toString(), value);
        if (msg.get("headers") instanceof Map<?, ?> headers) {
            headers.forEach((k, v) -> record.headers()
                    .add(k.toString(), v == null ? null : v.toString().getBytes(StandardCharsets.UTF_8)));
        }
        try {
            RecordMetadata meta = producer().send(record).get();
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("topic", meta.topic());
            result.put("partition", meta.partition());
            result.put("offset", meta.offset());
            return result;
        } catch (Exception e) {
            throw new IllegalStateException("could not send to " + topic + ": " + e.getMessage(), e);
        }
    }

    /**
     * Starts reading a topic from its current end, so only messages sent after this call are seen.
     * Call it before sending the message the test waits for.
     */
    public TopicListener listen(String topic, String format, String schema) {
        return new TopicListener(topic, format, schema);
    }

    public TopicListener listen(String topic) {
        return listen(topic, "json", null);
    }

    private KafkaProducer<String, byte[]> producer() {
        if (producer == null) {
            Properties p = new Properties();
            p.putAll(base);
            p.putIfAbsent("acks", "all");
            p.putIfAbsent("enable.idempotence", "true");
            producer = new KafkaProducer<>(p, new StringSerializer(), new ByteArraySerializer());
        }
        return producer;
    }

    static byte[] encode(String format, Object value, Object schema) {
        if (value == null) {
            return null;
        }
        return switch (format) {
            case "avro" -> AvroCodec.encode(requiredSchema(schema), value);
            case "json" -> (value instanceof String s ? s : JsonUtils.toJson(value))
                    .getBytes(StandardCharsets.UTF_8);
            case "string" -> value.toString().getBytes(StandardCharsets.UTF_8);
            default -> throw new IllegalArgumentException("unknown format: " + format + " (string, json, avro)");
        };
    }

    static Object decode(String format, byte[] value, String schema) {
        if (value == null) {
            return null;
        }
        return switch (format) {
            case "avro" -> AvroCodec.decodeToMap(requiredSchema(schema), value);
            case "json" -> JsonUtils.fromJson(new String(value, StandardCharsets.UTF_8));
            default -> new String(value, StandardCharsets.UTF_8);
        };
    }

    private static String requiredSchema(Object schema) {
        if (schema == null) {
            throw new IllegalArgumentException("format 'avro' needs a schema, e.g. classpath:schemas/x.avsc");
        }
        return schema.toString();
    }

    private static String required(Map<String, Object> msg, String key) {
        Object v = msg.get(key);
        if (v == null) {
            throw new IllegalArgumentException("message needs '" + key + "'");
        }
        return v.toString();
    }

    @Override
    public synchronized void close() {
        if (producer != null) {
            producer.close(Duration.ofSeconds(5));
            producer = null;
        }
    }

    /** Reads one topic and keeps every record it has seen. */
    public class TopicListener implements AutoCloseable {

        private final String topic;
        private final String format;
        private final String schema;
        private final KafkaConsumer<String, byte[]> consumer;
        private final List<Map<String, Object>> seen = new ArrayList<>();

        TopicListener(String topic, String format, String schema) {
            this.topic = topic;
            this.format = format == null ? "json" : format;
            this.schema = schema;
            Properties p = new Properties();
            p.putAll(base);
            // a group of its own, so test runs never take messages from the service or from each other
            p.putIfAbsent("group.id", "karate-" + UUID.randomUUID());
            p.putIfAbsent("enable.auto.commit", "false");
            p.putIfAbsent("isolation.level", "read_committed");
            consumer = new KafkaConsumer<>(p, new StringDeserializer(), new ByteArrayDeserializer());
            List<PartitionInfo> partitions = consumer.partitionsFor(topic, Duration.ofSeconds(30));
            if (partitions == null || partitions.isEmpty()) {
                consumer.close();
                throw new IllegalStateException("topic not found: " + topic);
            }
            List<TopicPartition> tps = partitions.stream()
                    .map(i -> new TopicPartition(topic, i.partition())).toList();
            consumer.assign(tps);
            consumer.seekToEnd(tps);
            tps.forEach(consumer::position); // fixes the start position now, before the test sends anything
        }

        /** Waits for a record with this key. Fails if none arrives in time. */
        public Map<String, Object> waitFor(String key, long timeoutMs) {
            long deadline = System.currentTimeMillis() + timeoutMs;
            while (true) {
                for (Map<String, Object> r : seen) {
                    if (key.equals(r.get("key"))) {
                        return r;
                    }
                }
                long left = deadline - System.currentTimeMillis();
                if (left <= 0) {
                    throw new AssertionError("no message with key " + key + " on " + topic + " within "
                            + timeoutMs + " ms (" + seen.size() + " other message(s) seen)");
                }
                poll(Math.min(left, 500));
            }
        }

        /** Reads for this long and returns everything seen so far. */
        public List<Map<String, Object>> collect(long forMs) {
            long deadline = System.currentTimeMillis() + forMs;
            long left;
            while ((left = deadline - System.currentTimeMillis()) > 0) {
                poll(Math.min(left, 500));
            }
            return seen;
        }

        private void poll(long ms) {
            for (ConsumerRecord<String, byte[]> r : consumer.poll(Duration.ofMillis(ms))) {
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("key", r.key());
                m.put("value", decode(format, r.value(), schema));
                Map<String, String> headers = new LinkedHashMap<>();
                for (Header h : r.headers()) {
                    headers.put(h.key(), h.value() == null ? null : new String(h.value(), StandardCharsets.UTF_8));
                }
                m.put("headers", headers);
                m.put("partition", r.partition());
                m.put("offset", r.offset());
                m.put("timestamp", r.timestamp());
                seen.add(m);
            }
        }

        @Override
        public void close() {
            consumer.close(Duration.ofSeconds(5));
        }
    }
}
