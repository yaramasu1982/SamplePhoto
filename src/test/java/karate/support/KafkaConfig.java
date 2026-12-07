package karate.support;

import java.util.Map;
import java.util.Properties;
import java.util.TreeMap;

/**
 * Turns the {@code kafka} section of karate-config.js into Kafka client properties.
 *
 * <p>Supports the security options in the requirements (KAF-01 to KAF-08): PLAINTEXT, SSL, and SASL with
 * PLAIN, SCRAM-SHA-256, SCRAM-SHA-512 or AWS_MSK_IAM. For AWS_MSK_IAM, run Gradle with -PmskIam so the
 * aws-msk-iam-auth library is on the classpath, and give AWS credentials the usual way (environment
 * variables, profile or role).
 */
public final class KafkaConfig {

    private KafkaConfig() {
    }

    /** Client properties as a map, for checking from a feature file. */
    public static Map<String, String> toMap(Map<String, Object> cfg) {
        Map<String, String> map = new TreeMap<>();
        toProperties(cfg).forEach((k, v) -> map.put(k.toString(), v.toString()));
        return map;
    }

    public static Properties toProperties(Map<String, Object> cfg) {
        Properties p = new Properties();
        String bootstrap = text(cfg, "bootstrapServers");
        if (bootstrap == null) {
            throw new IllegalArgumentException("kafka.bootstrapServers is not set (KAFKA_BOOTSTRAP_SERVERS)");
        }
        p.put("bootstrap.servers", bootstrap);

        String protocol = text(cfg, "securityProtocol");
        p.put("security.protocol", protocol == null ? "PLAINTEXT" : protocol);
        putIfSet(p, "client.id", text(cfg, "clientId"));

        String mechanism = text(cfg, "saslMechanism");
        if (mechanism != null) {
            p.put("sasl.mechanism", mechanism);
            String user = text(cfg, "saslUsername");
            String password = text(cfg, "saslPassword");
            switch (mechanism) {
                case "AWS_MSK_IAM":
                    p.put("sasl.jaas.config", "software.amazon.msk.auth.iam.IAMLoginModule required;");
                    p.put("sasl.client.callback.handler.class",
                            "software.amazon.msk.auth.iam.IAMClientCallbackHandler");
                    break;
                case "PLAIN":
                    p.put("sasl.jaas.config", jaas("org.apache.kafka.common.security.plain.PlainLoginModule",
                            user, password));
                    break;
                case "SCRAM-SHA-256":
                case "SCRAM-SHA-512":
                    p.put("sasl.jaas.config", jaas("org.apache.kafka.common.security.scram.ScramLoginModule",
                            user, password));
                    break;
                default:
                    // e.g. OAUTHBEARER: give sasl.jaas.config and the callback handler in kafka.extra
                    break;
            }
        }

        putIfSet(p, "ssl.truststore.location", text(cfg, "truststoreLocation"));
        putIfSet(p, "ssl.truststore.password", text(cfg, "truststorePassword"));
        putIfSet(p, "ssl.keystore.location", text(cfg, "keystoreLocation"));
        putIfSet(p, "ssl.keystore.password", text(cfg, "keystorePassword"));
        putIfSet(p, "ssl.key.password", text(cfg, "keyPassword"));

        // anything else, as raw Kafka properties, wins over the values above
        Object extra = cfg.get("extra");
        if (extra instanceof Map<?, ?> m) {
            m.forEach((k, v) -> {
                if (v != null) {
                    p.put(k.toString(), v.toString());
                }
            });
        }
        return p;
    }

    /** The properties with every password and JAAS value hidden, safe to print (RUN-05). */
    public static String describe(Map<String, String> props) {
        Map<String, String> safe = new TreeMap<>();
        props.forEach((k, v) -> safe.put(k, isSecret(k) ? "****" : v));
        return safe.toString();
    }

    static boolean isSecret(String key) {
        return key.contains("password") || key.contains("jaas") || key.contains("secret");
    }

    private static String jaas(String module, String user, String password) {
        if (user == null || password == null) {
            throw new IllegalArgumentException(
                    "SASL needs kafka.saslUsername (KAFKA_SASL_USERNAME) and KAFKA_SASL_PASSWORD");
        }
        return module + " required username=\"" + user + "\" password=\"" + password + "\";";
    }

    private static void putIfSet(Properties p, String key, String value) {
        if (value != null) {
            p.put(key, value);
        }
    }

    static String text(Map<String, Object> cfg, String key) {
        Object v = cfg.get(key);
        if (v == null) {
            return null;
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : s;
    }
}
