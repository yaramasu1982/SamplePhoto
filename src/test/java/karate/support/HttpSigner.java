package karate.support;

import com.intuit.karate.JsonUtils;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Signs requests to the linking API with HTTP Message Signatures (RFC 9421), as the API requires
 * (Signature-Input and Signature headers, plus Content-Digest for the payload).
 *
 * <p>Config ({@code linkingService.signing}):
 * <ul>
 *   <li>mode: "rfc9421" (sign) or "none" (send placeholder headers, for a service with checks switched off)</li>
 *   <li>keyId: the key id the service knows the test key by</li>
 *   <li>privateKeyPath: PKCS#8 PEM file with an Ed25519 private key. If not set, a new key is made for the run,
 *       which only works when the service does not check signatures, or trusts {@link #publicKeyPem()}</li>
 * </ul>
 *
 * <p>Covered components: "@method", "@path" and, when there is a body, "content-digest". The exact components
 * and algorithm the service expects are still to be confirmed against the contract.
 *
 * <pre>
 * * def HttpSigner = Java.type('karate.support.HttpSigner')
 * * def signer = new HttpSigner(linkingService.signing)
 * * def signed = signer.sign('POST', '/transactions', payload)
 * * headers signed.headers
 * * request signed.body
 * </pre>
 */
public class HttpSigner {

    private static final String LABEL = "sig1";

    private final String mode;
    private final String keyId;
    private final PrivateKey privateKey;
    private final PublicKey publicKey;

    public HttpSigner(Map<String, Object> cfg) {
        String m = KafkaConfig.text(cfg, "mode");
        this.mode = m == null ? "rfc9421" : m;
        String k = KafkaConfig.text(cfg, "keyId");
        this.keyId = k == null ? "karate-test-key" : k;
        String path = KafkaConfig.text(cfg, "privateKeyPath");
        try {
            if (path != null) {
                this.privateKey = readPrivateKey(path);
                this.publicKey = null;
            } else {
                KeyPair pair = KeyPairGenerator.getInstance("Ed25519").generateKeyPair();
                this.privateKey = pair.getPrivate();
                this.publicKey = pair.getPublic();
            }
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("cannot load the signing key: " + e.getMessage(), e);
        }
    }

    /**
     * Returns { body: the exact JSON text to send, headers: Content-Type, Content-Digest, Signature-Input,
     * Signature }. Send the body text as it is: the digest and signature cover these exact bytes.
     * payload: a map from a feature file, a JSON string, or null for no body.
     */
    public Map<String, Object> sign(String method, String path, Object payload) {
        String body = payload == null ? null : payload instanceof String s ? s : JsonUtils.toJson(payload);
        Map<String, String> headers = new LinkedHashMap<>();
        if (body != null) {
            headers.put("Content-Type", "application/json");
            headers.put("Content-Digest", contentDigest(body));
        }
        if ("none".equals(mode)) {
            headers.put("Signature-Input", LABEL + "=(\"@method\" \"@path\");keyid=\"" + keyId + "\"");
            headers.put("Signature", LABEL + "=:dGVzdA==:");
        } else {
            long created = System.currentTimeMillis() / 1000;
            String components = body == null ? "(\"@method\" \"@path\")" : "(\"@method\" \"@path\" \"content-digest\")";
            String params = components + ";created=" + created + ";keyid=\"" + keyId + "\";alg=\"ed25519\"";
            StringBuilder base = new StringBuilder()
                    .append("\"@method\": ").append(method.toUpperCase()).append('\n')
                    .append("\"@path\": ").append(path).append('\n');
            if (body != null) {
                base.append("\"content-digest\": ").append(headers.get("Content-Digest")).append('\n');
            }
            base.append("\"@signature-params\": ").append(params);
            headers.put("Signature-Input", LABEL + "=" + params);
            headers.put("Signature", LABEL + "=:" + signBase(base.toString()) + ":");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("body", body);
        result.put("headers", headers);
        return result;
    }

    /** RFC 9530 Content-Digest with SHA-256. */
    public static String contentDigest(String body) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(body.getBytes(StandardCharsets.UTF_8));
            return "sha-256=:" + Base64.getEncoder().encodeToString(hash) + ":";
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /** The public key of a key made for this run, to give to the service; null when a key file is used. */
    public String publicKeyPem() {
        if (publicKey == null) {
            return null;
        }
        return "-----BEGIN PUBLIC KEY-----\n"
                + Base64.getMimeEncoder(64, "\n".getBytes(StandardCharsets.US_ASCII)).encodeToString(publicKey.getEncoded())
                + "\n-----END PUBLIC KEY-----";
    }

    /**
     * Checks a signature made by {@link #sign} with this run's key. For the framework's own tests; the service's
     * response signatures need the service's public key instead.
     */
    @SuppressWarnings("unchecked")
    public boolean verify(String method, String path, Map<String, Object> signed) {
        if (publicKey == null) {
            throw new IllegalStateException("verify needs the run's own key (no privateKeyPath)");
        }
        Map<String, String> headers = (Map<String, String>) signed.get("headers");
        String params = headers.get("Signature-Input").substring(LABEL.length() + 1);
        String sig = headers.get("Signature");
        sig = sig.substring(LABEL.length() + 2, sig.length() - 1);
        StringBuilder base = new StringBuilder()
                .append("\"@method\": ").append(method.toUpperCase()).append('\n')
                .append("\"@path\": ").append(path).append('\n');
        if (signed.get("body") != null) {
            base.append("\"content-digest\": ").append(contentDigest((String) signed.get("body"))).append('\n');
        }
        base.append("\"@signature-params\": ").append(params);
        try {
            Signature s = Signature.getInstance("Ed25519");
            s.initVerify(publicKey);
            s.update(base.toString().getBytes(StandardCharsets.UTF_8));
            return s.verify(Base64.getDecoder().decode(sig));
        } catch (GeneralSecurityException | IllegalArgumentException e) {
            return false;
        }
    }

    private String signBase(String base) {
        try {
            Signature s = Signature.getInstance("Ed25519");
            s.initSign(privateKey);
            s.update(base.getBytes(StandardCharsets.UTF_8));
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
