# test-automation-kafka-karate

Starter Gradle project for Karate tests against Kafka and PostgreSQL, without Spring. Forked from the
[`karate-kafka-gradle`](https://github.com/ksmuvva/sun_kafka/tree/main/karate-kafka-gradle) folder of
[ksmuvva/sun_kafka](https://github.com/ksmuvva/sun_kafka) (commit `dd8220d`); see that repository's
`docs/GRADLE-MIGRATION.md` for the Maven-to-Gradle mapping.

```
test-automation-kafka-karate/
  build.gradle                      Karate, Kafka and PostgreSQL dependencies
  settings.gradle
  src/test/java/karate/KarateRunner.java      runs every feature file
  src/test/resources/features/      put .feature files here (empty for now)
```

Run it (needs Java 21; the wrapper downloads Gradle the first time):

```bash
./gradlew test          # Windows: gradlew.bat test
```

With no feature files the run passes with zero scenarios. Reports: `build/karate-reports/karate-summary.html`.

Kafka and PostgreSQL are not started by this project. Point your features at a running Kafka (default port 9092) and
PostgreSQL (default port 5432), for example the ones from `docker compose up -d` in the root of ksmuvva/sun_kafka.
