package karate.support;

import com.intuit.karate.JsonUtils;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.apache.avro.Schema;
import org.apache.avro.generic.GenericDatumReader;
import org.apache.avro.generic.GenericDatumWriter;
import org.apache.avro.io.BinaryEncoder;
import org.apache.avro.io.DecoderFactory;
import org.apache.avro.io.EncoderFactory;
import org.apache.avro.io.JsonEncoder;

/**
 * Encodes JSON to Avro binary and back, using an .avsc schema (requirements DEC-04).
 *
 * <p>This is plain Avro binary, with no schema registry framing. Once the registry is chosen (DEC-05),
 * messages must use that registry's serializer so the service can read them; see build.gradle.
 *
 * <p>Values use Avro's JSON encoding: a field whose type is a union such as ["null","string"] is written as
 * {"string": "value"} or null.
 */
public final class AvroCodec {

    private static final Map<String, Schema> SCHEMAS = new ConcurrentHashMap<>();

    private AvroCodec() {
    }

    /** Loads a schema from "classpath:..." or a file path. */
    public static Schema schema(String location) {
        return SCHEMAS.computeIfAbsent(location, l -> new Schema.Parser().parse(read(l)));
    }

    /** value: a map from a feature file, or a JSON string. */
    public static byte[] encode(String schemaLocation, Object value) {
        Schema schema = schema(schemaLocation);
        String json = value instanceof String s ? s : JsonUtils.toJson(value);
        try {
            Object datum = new GenericDatumReader<>(schema)
                    .read(null, DecoderFactory.get().jsonDecoder(schema, json));
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            BinaryEncoder encoder = EncoderFactory.get().binaryEncoder(out, null);
            new GenericDatumWriter<>(schema).write(datum, encoder);
            encoder.flush();
            return out.toByteArray();
        } catch (IOException | RuntimeException e) {
            throw new IllegalArgumentException("value does not match schema " + schemaLocation + ": "
                    + e.getMessage() + "\nvalue: " + json, e);
        }
    }

    /** Avro binary to a JSON string. */
    public static String decode(String schemaLocation, byte[] bytes) {
        Schema schema = schema(schemaLocation);
        try {
            Object datum = new GenericDatumReader<>(schema)
                    .read(null, DecoderFactory.get().binaryDecoder(bytes, null));
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            JsonEncoder encoder = EncoderFactory.get().jsonEncoder(schema, out);
            new GenericDatumWriter<>(schema).write(datum, encoder);
            encoder.flush();
            return out.toString(StandardCharsets.UTF_8);
        } catch (IOException e) {
            throw new UncheckedIOException("cannot decode with schema " + schemaLocation, e);
        }
    }

    /** Avro binary to a map, for matching in a feature file. */
    public static Object decodeToMap(String schemaLocation, byte[] bytes) {
        return JsonUtils.fromJson(decode(schemaLocation, bytes));
    }

    static String read(String location) {
        try {
            if (location.startsWith("classpath:")) {
                String path = location.substring("classpath:".length()).replaceFirst("^/", "");
                try (InputStream in = AvroCodec.class.getClassLoader().getResourceAsStream(path)) {
                    if (in == null) {
                        throw new IllegalArgumentException("not found on the classpath: " + location);
                    }
                    return new String(in.readAllBytes(), StandardCharsets.UTF_8);
                }
            }
            return Files.readString(Path.of(location));
        } catch (IOException e) {
            throw new UncheckedIOException("cannot read " + location, e);
        }
    }
}
