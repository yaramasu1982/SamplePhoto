# SamplePhoto

This repository holds a copy of [test-automation-kafka-karate](https://github.com/yaramasu1982/test-automation-kafka-karate), with its history.

Karate test framework for the linking service, which consumes Avro messages from Kafka and calls the EU
linking service. It produces and reads Kafka messages, checks PostgreSQL, and stubs the EU linking service.
Requirements: [docs/CONFIG-REQUIREMENTS.md](docs/CONFIG-REQUIREMENTS.md). Test strategy and plan: [docs/TEST-STRATEGY.md](docs/TEST-STRATEGY.md).

Originally forked from the [`karate-kafka-gradle`](https://github.com/ksmuvva/sun_kafka/tree/main/karate-kafka-gradle)
folder of ksmuvva/sun_kafka (commit `dd8220d`).

## Layout

```
build.gradle                                Karate, Kafka, Avro, PostgreSQL; optional MSK IAM (-PmskIam)
compose.yaml                                local Kafka and PostgreSQL for Podman (or Docker)
src/test/java/karate/
  KarateRunner.java                         runs the features, filtered by -Dkarate.tags
  support/KafkaConfig.java                  kafka config -> client properties (PLAINTEXT, SSL, SASL, MSK IAM)
  support/KafkaClient.java                  send messages; listen and wait for a key
  support/AvroCodec.java                    JSON <-> Avro binary from an .avsc schema
  support/DbClient.java                     SQL queries and polling
src/test/resources/
  karate-config.js                          loads config/<env>.json, applies overrides, stops on missing values
  config/local.json, dev.json, test.json    settings per environment (dev and test: TBD)
  schemas/link-request.avsc                 SAMPLE schema, to be replaced by the agreed one
  mocks/eu-linking-stub.feature             stub of the EU linking service
  features/framework/                       checks of the framework itself (no infrastructure)
  features/infra/          @infra           Kafka and PostgreSQL connection checks
  features/linking/        @service         end-to-end: message -> EU linking call -> database
```

## Run

Needs Java 21 (the wrapper downloads Gradle the first time). Windows: use `gradlew.bat`.

| What | Command | Needs |
|---|---|---|
| Framework checks (default) | `./gradlew test` | nothing |
| Kafka and PostgreSQL checks | `./gradlew test -Dkarate.tags=@infra` | `podman compose up -d` |
| End-to-end linking tests | `./gradlew test -Dkarate.tags=@service` | the above, plus the linking service running and pointed at the stub |
| Everything | `./gradlew test -Dkarate.tags=~@ignore` | all of the above |
| Another environment | add `-Dkarate.env=dev` | the dev settings (see below) |
| EU linking stub on its own | `./gradlew euLinkingStub` (port 8090, `-PstubPort=` to change) | nothing |

Report: `build/karate-reports/karate-summary.html`.

## Configuration

`karate-config.js` reads `src/test/resources/config/<karate.env>.json` (default `local`), then lets an
environment variable or `-DNAME=value` override any value:

| Setting | Override |
|---|---|
| Kafka brokers, security, SASL mechanism and user | `KAFKA_BOOTSTRAP_SERVERS`, `KAFKA_SECURITY_PROTOCOL`, `KAFKA_SASL_MECHANISM`, `KAFKA_SASL_USERNAME` |
| Topics | `KAFKA_TOPIC_INPUT`, `KAFKA_TOPIC_OUTPUT`, `KAFKA_TOPIC_DLQ` |
| Schema registry | `SCHEMA_REGISTRY_TYPE`, `SCHEMA_REGISTRY_URL` |
| Database | `DB_URL`, `DB_USERNAME` |
| Services | `LINKING_SERVICE_BASE_URL`, `EU_LINKING_BASE_URL`, `EU_LINKING_STUB_PORT` |

Secrets are read **only from environment variables**: `KAFKA_SASL_PASSWORD`, `KAFKA_TRUSTSTORE_PASSWORD`,
`KAFKA_KEYSTORE_PASSWORD`, `SCHEMA_REGISTRY_AUTH`, `DB_PASSWORD`, `EU_LINKING_AUTH`.

If a required value is missing or still `TBD`, the run stops at once and lists each one with the variable
to set. `dev.json` and `test.json` are mostly `TBD` until the project settings are known.

**AWS MSK with IAM authentication:** set `saslMechanism` to `AWS_MSK_IAM` (already the default in `dev.json`
and `test.json`), run Gradle with `-PmskIam`, and provide AWS credentials the usual way (environment
variables, profile or role).

## Still open (see the requirements document)

- Real topic names, the Avro schema, and the table that records processed messages.
- Schema registry: AWS Glue, Confluent or none (DEC-05). Messages are plain Avro binary until then; once it
  is chosen, add its serializer (commented in `build.gradle`) so the service can read test messages.
- The EU linking API: path, request and authentication. The stub uses `POST /links` as a placeholder.
- Maven or Gradle (DEC-03). The framework is on Gradle today.
