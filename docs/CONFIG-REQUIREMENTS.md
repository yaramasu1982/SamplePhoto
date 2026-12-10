# Configuration Requirements: Karate + Kafka + PostgreSQL Test Automation

| Item | Value |
|---|---|
| Project | test-automation-kafka-karate (to run inside the `linking-service` project) |
| Note | Programme-specific names replaced by neutral ones |
| Document status | **Draft v0.4**: framework built to these requirements (Appendix B); Kafka and database values still needed |
| Date | 2026-12-07 (v0.1 and v0.2: 2026-12-06) |

Values marked **`TBD`** come from the project settings the owner will supply. Everything else is a
requirement on how the test framework reads and uses those settings.

---

## 0. Project summary (from the team, 2026-12-07)

The linking service **consumes messages from a Kafka topic and calls the partner linking service**. It
also exposes its own endpoints and validates messages. It runs on **AWS**; which AWS service hosts it
is not decided yet.

### 0.1 Decisions and their status

| ID | Topic | Decision | Status |
|---|---|---|---|
| DEC-01 | Hosting | AWS. Compute service (e.g. ECS, EKS, Lambda) not chosen. | Open |
| DEC-02 | Kafka in AWS | AWS MSK is the likely option (implied by the schema registry discussion). | To confirm |
| DEC-03 | Build tool | Maven or Gradle. Maven is more declarative but less customisable. The current project and this suite already use Gradle. | Open |
| DEC-04 | Message format | Standardise on **Avro**. | Agreed |
| DEC-05 | Schema registry | Explore using one, possibly an AWS option that works with MSK. | To explore |
| DEC-06 | Java version | Start on **Java 21** (team knows it, works with current Spring Boot). | Agreed |
| DEC-07 | Java upgrade | Consider **Java 25** later (Spring 7, Jackson 3), weighing the client's wish for the latest version against the organisation's current LTS version. | Future |
| DEC-08 | Local environment | **Podman** with Kafka and PostgreSQL installed locally. Separate task. | Agreed |

### 0.2 Initial tasks

| ID | Task |
|---|---|
| TASK-01 | Get access to the GitHub repository. |
| TASK-02 | Get access to AWS. |
| TASK-03 | Set up a basic application with dependencies for exposing endpoints, connecting to Kafka and doing validations. |
| TASK-04 | Separate task: set up Podman and run Kafka and PostgreSQL locally. |
| TASK-05 | Agree the Avro schemas and choose the schema registry. |

### 0.3 What this means for the test configuration

| ID | Requirement |
|---|---|
| PRJ-01 | Besides Kafka and PostgreSQL, the suite needs the address of the **partner linking service** (or a stub of it) for each environment, so tests can check that consuming a message causes the expected call. See section 5a. |
| PRJ-02 | The suite needs the base URL of the **linking service's own endpoints** for each environment (section 5a). |
| PRJ-03 | Messages are **Avro**. The test producer and consumer must use the same serializer and registry as the service (section 5.4). |
| PRJ-04 | Kafka security must support **MSK IAM authentication** as well as SASL/SCRAM and TLS, depending on what the MSK cluster uses (KAF-03). |
| PRJ-05 | The `local` environment points at the **Podman** Kafka and PostgreSQL (section 4). |
| PRJ-06 | The suite builds and runs on **Java 21** now and must be checked on Java 25 before the service moves to it. |
| PRJ-07 | The suite follows whichever build tool is chosen (DEC-03). It is on Gradle today; if Maven is chosen, it moves to a Maven module with the same dependencies. |

## 1. Purpose

The test suite (Karate feature files run by Gradle, see `build.gradle` and `KarateRunner.java`) must
connect to the project's real Kafka cluster and PostgreSQL database. This document lists every setting
the suite needs, where each comes from, and how the framework must load it, so the tests can be built
against the project's actual environment.

## 2. Scope

**In scope**

- Kafka connection, security, topics, consumer and producer settings
- Schema Registry / Avro settings, if the project uses them
- PostgreSQL connection settings and the tables the tests check
- Environment selection (local, dev, test, ...) through `karate.env`
- Handling of secrets (passwords, keys, certificates)

**Out of scope**

- Starting or provisioning Kafka or PostgreSQL (the suite uses running instances)
- Application code under test

## 2a. Host project (from the screenshot, 2026-12-06)

The suite does not run as its own repository. It sits inside an existing multi-module Gradle project:

```
linking-service/                          root Gradle build (feature branch)
  .gitattributes  .gitignore
  build.gradle  settings.gradle  gradle.properties
  gradlew  gradlew.bat  gradle/wrapper/
  linking-service-api/                    application module (service under test)
  linking-service-spec/                   specification module (API / message contracts)
  tests/
    karate-kafka-gradle/                  this test suite
      build.gradle  README.md
      src/test/java/karate/KarateRunner.java
      src/test/resources/features/.gitkeep
```

Observed: `tests/karate-kafka-gradle` has its own `build.gradle` but **no** `settings.gradle`,
`gradlew` or `gradle/wrapper` of its own, so it is built by the root project's Gradle build.

### 2b. Integration requirements

| ID | Requirement |
|---|---|
| INT-01 | The root `settings.gradle` includes the suite, e.g. `include 'tests:karate-kafka-gradle'`, so `./gradlew :tests:karate-kafka-gradle:test` runs it from the root. |
| INT-02 | The suite uses the root Gradle wrapper. No second wrapper or `settings.gradle` inside `tests/karate-kafka-gradle`. |
| INT-03 | The Karate tests do **not** run in the normal root `./gradlew build` / `test` (they need live Kafka and PostgreSQL). They run only when called explicitly, or with a flag such as `-PkarateTests`. |
| INT-04 | The suite's Java version matches the root build (currently Java 21 in the suite's `build.gradle`; root value `TBD`). |
| INT-05 | Dependency versions (Karate, kafka-clients, PostgreSQL driver) are aligned with the versions the service uses, preferably taken from `gradle.properties` or the root build instead of being repeated. Root values `TBD`. |
| INT-06 | Kafka, database and topic settings for the tests are taken from the same values the service uses (`linking-service-api` application config), so tests and service always point at the same environment. |
| INT-07 | If `linking-service-spec` defines the message contracts (JSON Schema, Avro, OpenAPI/AsyncAPI), the tests build their messages and checks from those files rather than from copies. To confirm. |
| INT-08 | The root `.gitignore` covers `tests/karate-kafka-gradle/build/`. |

## 3. Configuration sources

| ID | Requirement |
|---|---|
| CFG-SRC-01 | All settings are loaded from a single `src/test/resources/karate-config.js`, which returns one config object for the chosen environment. |
| CFG-SRC-02 | The environment is chosen with the system property `karate.env` (default `local`), e.g. `./gradlew test -Dkarate.env=dev`. `build.gradle` already passes this property through. |
| CFG-SRC-03 | Non-secret values per environment are kept in files under `src/test/resources/config/<env>.json` (or inside `karate-config.js`). |
| CFG-SRC-04 | Any value can be overridden by an environment variable or `-D` system property without editing files (needed for CI). |
| CFG-SRC-05 | Secrets are never committed. They are read from environment variables only (see section 8). |
| CFG-SRC-06 | If a required setting is missing, the run fails at start with a message naming the missing setting. |

## 4. Environments

| Environment | `karate.env` | Kafka | PostgreSQL | Notes |
|---|---|---|---|---|
| Local | `local` | `localhost:9092` (default) | `localhost:5432` (default) | Podman containers (TASK-04), e.g. `podman compose up -d` |
| Dev | `TBD` | `TBD` | `TBD` | |
| Test / QA | `TBD` | `TBD` | `TBD` | |
| Other | `TBD` | `TBD` | `TBD` | |

## 5. Kafka settings

### 5.1 Connection and security

| ID | Setting (Kafka property) | Required | Value from project settings |
|---|---|---|---|
| KAF-01 | `bootstrap.servers` | Yes | `TBD` |
| KAF-02 | `security.protocol` (PLAINTEXT / SSL / SASL_PLAINTEXT / SASL_SSL) | Yes | `TBD` |
| KAF-03 | `sasl.mechanism` (PLAIN / SCRAM-SHA-256 / SCRAM-SHA-512 / OAUTHBEARER / AWS_MSK_IAM). MSK IAM also needs the `aws-msk-iam-auth` library and AWS credentials. | If SASL | `TBD` |
| KAF-04 | `sasl.jaas.config` username | If SASL | `TBD` |
| KAF-05 | `sasl.jaas.config` password | If SASL | **secret**, env var |
| KAF-06 | `ssl.truststore.location` / `ssl.truststore.password` | If SSL | `TBD` / **secret** |
| KAF-07 | `ssl.keystore.location` / `ssl.keystore.password` / `ssl.key.password` | If mutual TLS | `TBD` / **secret** |
| KAF-08 | `client.id` | No | `TBD` |

### 5.2 Topics

| ID | Topic | Purpose (test produces / consumes) | Key type | Value format (JSON / Avro / String) | Partitions |
|---|---|---|---|---|---|
| TOP-01 | `TBD` | `TBD` | `TBD` | `TBD` | `TBD` |
| TOP-02 | `TBD` | `TBD` | `TBD` | `TBD` | `TBD` |
| TOP-03 (DLQ / retry, if any) | `TBD` | `TBD` | `TBD` | `TBD` | `TBD` |

### 5.3 Producer and consumer

| ID | Setting | Default proposed | Value from project settings |
|---|---|---|---|
| KAF-P-01 | `key.serializer` / `value.serializer` | `StringSerializer` | `TBD` |
| KAF-P-02 | `acks` | `all` | `TBD` |
| KAF-P-03 | `enable.idempotence` | `true` | `TBD` |
| KAF-C-01 | `group.id` | unique per test run (e.g. `karate-<timestamp>`) | `TBD` |
| KAF-C-02 | `auto.offset.reset` | `earliest` | `TBD` |
| KAF-C-03 | `key.deserializer` / `value.deserializer` | `StringDeserializer` | `TBD` |
| KAF-C-04 | `isolation.level` | `read_committed` | `TBD` |
| KAF-C-05 | Max wait for an expected message | 30 s | `TBD` |

### 5.4 Avro and schema registry (Avro agreed, DEC-04; registry to explore, DEC-05)

The registry choice decides the library and settings the tests use:

| Option | Test dependency | Main settings |
|---|---|---|
| AWS Glue Schema Registry (AWS's registry that works with MSK) | `software.amazon.glue:schema-registry-serde` | AWS region, registry name, AWS credentials |
| Confluent Schema Registry (self-hosted or Confluent Cloud) | `io.confluent:kafka-avro-serializer` (Confluent Maven repository) | `schema.registry.url`, basic auth |
| No registry (schemas in the repository only) | `org.apache.avro:avro` | path to `.avsc` files |

| ID | Setting | Required | Value from project settings |
|---|---|---|---|
| SR-01 | Registry type (from the table above) | Yes | `TBD` (DEC-05) |
| SR-02 | Registry URL, or AWS region and registry name | If registry | `TBD` |
| SR-03 | Registry credentials | If secured | **secret**, env var |
| SR-04 | Schema subjects / `.avsc` files and where they live (e.g. `linking-service-spec`) | Yes | `TBD` |
| SR-05 | Compatibility rule (BACKWARD / FORWARD / FULL) | No | `TBD` |
| SR-06 | Local (Podman) registry, so local runs match AWS | If registry | `TBD` |

## 5a. HTTP endpoints

| ID | Setting | Required | Value from project settings |
|---|---|---|---|
| HTTP-01 | Linking service base URL (its own endpoints) | Yes | `TBD` |
| HTTP-02 | Partner linking service base URL | Yes | `TBD` |
| HTTP-03 | Partner linking service authentication (API key, OAuth client, mTLS) | `TBD` | **secret**, env var |
| HTTP-04 | Stub or mock of the partner linking service for local and test runs (e.g. Karate mock server or WireMock), so tests can see the calls the service makes | Yes | `TBD` |
| HTTP-05 | Timeouts for HTTP calls | No | `TBD` |

## 6. PostgreSQL settings

| ID | Setting | Required | Value from project settings |
|---|---|---|---|
| DB-01 | Host | Yes | `TBD` |
| DB-02 | Port | Yes | `TBD` (default 5432) |
| DB-03 | Database name | Yes | `TBD` |
| DB-04 | Schema | No | `TBD` (default `public`) |
| DB-05 | Username | Yes | `TBD` |
| DB-06 | Password | Yes | **secret**, env var |
| DB-07 | SSL mode (`sslmode`) | No | `TBD` |
| DB-08 | JDBC URL built as `jdbc:postgresql://<host>:<port>/<db>` | Yes | derived |
| DB-09 | Tables the tests check (e.g. `processed_message`) and key columns | Yes | `TBD` |
| DB-10 | Can tests insert/delete test data, or read only? | Yes | `TBD` |

## 7. Test run settings

| ID | Requirement |
|---|---|
| RUN-01 | Scenarios run on one thread (already set in `KarateRunner`), because they share topics and tables. |
| RUN-02 | Test data uses a unique id per run (e.g. a UUID in the message key) so runs don't read each other's messages or rows. |
| RUN-03 | Polling timeouts (Kafka consume, DB check) are configurable per environment. |
| RUN-04 | Reports go to `build/karate-reports/karate-summary.html`. |
| RUN-05 | Logs must not print passwords, keys or full JAAS strings. |

## 8. Secrets

| ID | Secret | Environment variable (proposed) |
|---|---|---|
| SEC-01 | Kafka SASL password | `KAFKA_SASL_PASSWORD` |
| SEC-02 | Kafka truststore / keystore passwords | `KAFKA_TRUSTSTORE_PASSWORD`, `KAFKA_KEYSTORE_PASSWORD` |
| SEC-03 | Schema Registry credentials | `SCHEMA_REGISTRY_AUTH` |
| SEC-04 | PostgreSQL password | `DB_PASSWORD` |

- Secret values must not appear in the repository, screenshots attached to this document, or reports.
- Certificate files (`.jks`, `.p12`, `.pem`) are not committed. Their paths are given per environment.

## 9. Acceptance criteria

1. `./gradlew test -Dkarate.env=<env>` connects to that environment's Kafka and PostgreSQL using only
   `karate-config.js`, the environment file and environment variables.
2. A smoke feature can produce a message to each input topic, consume it from the expected output topic,
   and find the matching row in PostgreSQL.
3. Running without a required setting fails immediately with a clear message.
4. No secret is present in git history or in `build/karate-reports`.

## 10. Open questions for the project owner

1. Which environments must the suite run against, and which is the default?
2. Kafka security: plain, SSL, or SASL (which mechanism)?
3. Message format on each topic: JSON, Avro (Schema Registry), or plain string?
4. Which topics are inputs, outputs, retry or dead-letter?
5. Which PostgreSQL tables and columns show that a message was processed?
6. May the tests write and clean up data in the database, or only read?
7. Will the suite run in CI? If yes, which CI and how are secrets provided there?
8. Should the Karate tests be part of the root build, or run only on demand (INT-03)?
9. Does `linking-service-spec` hold the Kafka message schemas the tests should use (INT-07)?
10. Which AWS service will host the linking service (DEC-01), and is Kafka on MSK (DEC-02)?
11. Maven or Gradle (DEC-03)? The suite follows the choice.
12. Which schema registry: AWS Glue, Confluent, or none (DEC-05)?
13. How does the linking service call the partner linking service (REST, authentication), and may tests use a stub of it in test environments (HTTP-04)?
14. If the MSK cluster uses IAM authentication, how do tests get AWS credentials locally and in CI?
15. When would a move to Java 25 be decided, and by whom (DEC-07)?

## Appendix A: Project settings received

| Date | What was received | Used for |
|---|---|---|
| 2026-12-07 | Project summary from the team (Kafka consumer calling the partner linking service, AWS, Avro, Podman, Java 21) | Section 0, 5.4, 5a, KAF-03, local environment, questions 10-15 |
| 2026-12-06 | IntelliJ screenshot of the project tree and `tests/karate-kafka-gradle/build.gradle` | Sections 2a and 2b. It shows no Kafka, topic or database values. |

**Still needed** (screenshots or pasted text, with passwords and keys blurred or removed):

1. `linking-service-api/src/main/resources/application.yml` (or `application.properties`) and any
   `application-<env>.yml`: Kafka brokers, security, topics, consumer group, datasource URL and user.
2. Root `settings.gradle`: current modules, to add the test suite (INT-01).
3. Root `build.gradle` and `gradle.properties`: Java version and library versions (INT-04, INT-05).
4. Contents of `linking-service-spec`: the message and API contract files (INT-07).
5. A `docker-compose.yml` or local setup, if the team uses one for Kafka and PostgreSQL.

Each value will be copied into the `TBD` cells above, with secrets replaced by their environment
variable names.

## Appendix B: Implementation status in the test framework (2026-12-07)

| Requirement | Status | Where |
|---|---|---|
| CFG-SRC-01 to 06 (config loading, env selection, overrides, secrets from env vars, stop on missing) | Done, tested | `karate-config.js`, `config/*.json`, `build.gradle` |
| Environments local / dev / test | Done; dev and test values `TBD` | `config/` |
| KAF-01 to KAF-08, PRJ-04 (PLAINTEXT, SSL, SASL PLAIN/SCRAM, MSK IAM) | Done; property building tested | `KafkaConfig.java` (`-PmskIam` adds the IAM library) |
| KAF-P-01 to 03, KAF-C-01 to 05 (producer and consumer settings) | Done | `KafkaClient.java` |
| PRJ-03, DEC-04 (Avro) | Done for plain Avro binary, tested | `AvroCodec.java`, `schemas/link-request.avsc` (sample) |
| SR-01 to SR-06 (schema registry) | Waiting for DEC-05 | dependency options commented in `build.gradle` |
| DB-01 to DB-10 (PostgreSQL) | Done | `DbClient.java` |
| HTTP-01 to HTTP-05, PRJ-01, PRJ-02 (endpoints, partner linking stub) | Stub done, tested; real API `TBD` | `mocks/eu-linking-stub.feature` |
| PRJ-05, DEC-08 (Podman local environment) | Done; not run here | `compose.yaml` |
| RUN-01 to RUN-05 (one thread, unique ids, timeouts, reports, no secrets in logs) | Done | `KarateRunner.java`, `KafkaConfig.describe` |
| PRJ-06 (Java 21 now, check 25 later) | Builds on Java 21 | `build.gradle` |
| INT-01 to INT-08 (inside the host project) | Not done: this repository is standalone | to do when moved into `tests/karate-kafka-gradle` |

Not yet run against real Kafka or PostgreSQL: the `@infra` and `@service` features.
