package karate.support;

import com.intuit.karate.JsonUtils;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyPairGenerator;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

/** RFC 9421 request signing (Ed25519). Without privateKeyPath a new key is made per run. */
public class HttpSigner {

    private final String mode;
    private final String keyId;
    private final PrivateKey privateKey;

    public HttpSigner(Map<String, Object> cfg) {
        this.mode = cfg.get("mode") == null ? "rfc9421" : cfg.get("mode").toString();
        this.keyId = cfg.get("keyId") == null ? null : cfg.get("keyId").toString();
        Object path = cfg.get("privateKeyPath");
        try {
            this.privateKey = path == null
                    ? KeyPairGenerator.getInstance("Ed25519").generateKeyPair().getPrivate()
                    : readPrivateKey(path.toString());
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("cannot load the signing key: " + e.getMessage(), e);
        }
    }

    public Map<String, Object> sign(String method, String path, Object payload) {
        return signAt(method, path, payload, System.currentTimeMillis() / 1000);
    }

    /** created in Unix seconds, to test the replay window */
    public Map<String, Object> signAt(String method, String path, Object payload, long created) {
        String body = payload == null ? null : payload instanceof String s ? s : JsonUtils.toJson(payload);
        Map<String, String> headers = new LinkedHashMap<>();
        if (body != null) {
            headers.put("Content-Type", "application/json");
            headers.put("Content-Digest", contentDigest(body));
        }
        if ("none".equals(mode)) {
            headers.put("Signature-Input", "sig1=(\"@method\" \"@path\" \"content-digest\")");
            headers.put("Signature", "sig1=:dGVzdA==:");
        } else {
            String components = body == null ? "(\"@method\" \"@path\")" : "(\"@method\" \"@path\" \"content-digest\")";
            String params = components + ";created=" + created
                    + (keyId == null ? "" : ";keyid=\"" + keyId + "\"") + ";alg=\"ed25519\"";
            // RFC 9421 signature base
            String base = "\"@method\": " + method.toUpperCase() + "\n"
                    + "\"@path\": " + path + "\n"
                    + (body == null ? "" : "\"content-digest\": " + headers.get("Content-Digest") + "\n")
                    + "\"@signature-params\": " + params;
            headers.put("Signature-Input", "sig1=" + params);
            headers.put("Signature", "sig1=:" + signText(base) + ":");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("body", body);
        result.put("headers", headers);
        return result;
    }

    /** RFC 9530 */
    public static String contentDigest(String body) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(body.getBytes(StandardCharsets.UTF_8));
            return "sha-256=:" + Base64.getEncoder().encodeToString(hash) + ":";
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private String signText(String text) {
        try {
            Signature s = Signature.getInstance("Ed25519");
            s.initSign(privateKey);
            s.update(text.getBytes(StandardCharsets.UTF_8));
            return Base64.getEncoder().encodeToString(s.sign());
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("signing failed: " + e.getMessage(), e);
        }
    }

    private static PrivateKey readPrivateKey(String path) throws GeneralSecurityException {
        try {
            String pem = Files.readString(Path.of(path))
                    .replaceAll("-----(BEGIN|END) PRIVATE KEY-----", "").replaceAll("\\s", "");
            return KeyFactory.getInstance("Ed25519").generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(pem)));
        } catch (IOException e) {
            throw new UncheckedIOException("cannot read " + path, e);
        }
    }
}
