# Configuration Requirements: Karate + Kafka + PostgreSQL Test Automation

| Item | Value |
|---|---|
| Project | test-automation-kafka-karate |
| Document status | **Draft v0.1**: waiting for the project settings (config screenshot from VS Code) |
| Date | 2026-12-06 |

Values marked **`TBD`** come from the project settings the owner will supply. Everything else is a
requirement on how the test framework reads and uses those settings.

---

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
| Local | `local` | `localhost:9092` (default) | `localhost:5432` (default) | e.g. `docker compose up -d` |
| Dev | `TBD` | `TBD` | `TBD` | |
| Test / QA | `TBD` | `TBD` | `TBD` | |
| Other | `TBD` | `TBD` | `TBD` | |

## 5. Kafka settings

### 5.1 Connection and security

| ID | Setting (Kafka property) | Required | Value from project settings |
|---|---|---|---|
| KAF-01 | `bootstrap.servers` | Yes | `TBD` |
| KAF-02 | `security.protocol` (PLAINTEXT / SSL / SASL_PLAINTEXT / SASL_SSL) | Yes | `TBD` |
| KAF-03 | `sasl.mechanism` (PLAIN / SCRAM-SHA-256 / SCRAM-SHA-512 / OAUTHBEARER) | If SASL | `TBD` |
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

### 5.4 Schema Registry (only if Avro / Protobuf is used)

| ID | Setting | Required | Value from project settings |
|---|---|---|---|
| SR-01 | `schema.registry.url` | If Avro | `TBD` |
| SR-02 | `basic.auth.user.info` | If secured | **secret**, env var |
| SR-03 | Schema subjects / `.avsc` files used | If Avro | `TBD` |

If Avro is needed, the Confluent Maven repository and `io.confluent:kafka-avro-serializer` must be
added to `build.gradle` (already noted there as a comment).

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

## Appendix A: Project settings received

_To be filled from the config screenshot (VS Code) the project owner provides. Each value will be
copied into the `TBD` cells above, with secrets replaced by their environment variable names._
