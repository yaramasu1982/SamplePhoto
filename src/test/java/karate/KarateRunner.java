package karate;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.intuit.karate.Results;
import com.intuit.karate.Runner;
import org.junit.jupiter.api.Test;

class KarateRunner {

    @Test
    void runFeatures() {
        Results results = Runner.path("classpath:features")
                .tags(System.getProperty("karate.tags", "~@ignore ~@signature ~@reconciliation").trim().split("\\s+"))
                .reportDir("build/karate-reports")
                .parallel(1); // tests share one service
        assertEquals(0, results.getFailCount(), results.getErrorMessages());
    }
}
