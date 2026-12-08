package karate;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.intuit.karate.Results;
import com.intuit.karate.Runner;
import org.junit.jupiter.api.Test;

/**
 * Runs the feature files under src/test/resources/features. HTML report: build/karate-reports/karate-summary.html
 *
 * <p>Which scenarios run is set by -Dkarate.tags, separated by spaces; each part must match. Default (set in
 * build.gradle): "~@infra ~@service ~@api", i.e. only scenarios that need no Kafka, database or running service.
 * Examples: -Dkarate.tags=@api (linking API), -Dkarate.tags=@infra (Kafka and PostgreSQL), -Dkarate.tags=~@ignore (everything).
 */
class KarateRunner {

    @Test
    void runFeatures() {
        String tags = System.getProperty("karate.tags", "~@infra ~@service ~@api").trim();
        // one thread: scenarios that share a Kafka topic or a database must not overlap
        Results results = Runner.path("classpath:features")
                .tags(tags.isEmpty() ? new String[0] : tags.split("\\s+"))
                .reportDir("build/karate-reports")
                .parallel(1);
        assertEquals(0, results.getFailCount(), results.getErrorMessages());
    }
}
