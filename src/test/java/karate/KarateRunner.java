package karate;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.intuit.karate.Results;
import com.intuit.karate.Runner;
import org.junit.jupiter.api.Test;

/**
 * Runs the feature files under src/test/resources/features.
 * Choose scenarios with -Dkarate.tags, space-separated (default: "~@ignore ~@signature",
 * as the dev service does not check signatures yet).
 * Report: build/karate-reports/karate-summary.html
 */
class KarateRunner {

    @Test
    void runFeatures() {
        Results results = Runner.path("classpath:features")
                .tags(System.getProperty("karate.tags", "~@ignore ~@signature").trim().split("\\s+"))
                .reportDir("build/karate-reports")
                .parallel(1); // one at a time: tests share the same service
        assertEquals(0, results.getFailCount(), results.getErrorMessages());
    }
}
