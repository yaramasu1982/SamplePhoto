# Test Strategy and Test Plan: Linking Service

| Item | Value |
|---|---|
| System under test | Linking service (`linking-service`): consumes Kafka messages and calls the partner linking service |
| Note | Programme-specific names replaced by neutral ones |
| Test framework | test-automation-kafka-karate (Karate + Kafka + Avro + PostgreSQL) |
| Related documents | [CONFIG-REQUIREMENTS.md](CONFIG-REQUIREMENTS.md) (requirement and decision IDs used below), [../README.md](../README.md) |
| Document status | **Draft v0.1** |
| Date | 2026-12-07 |

Items marked **`TBD`** depend on decisions or project settings that are still open (see the requirements
document, sections 0 and 10).

---

## Part A: Test strategy

### 1. Purpose

This document sets out how the linking service will be tested: what is tested, at which level, in which
environment, with which tools, and when testing is considered done. Part A (strategy) changes rarely.
Part B (plan) is updated as the project moves forward.

### 2. System overview

```
                 Kafka (AWS MSK, TBD)                                       partner linking service
 producer  --->  input topic  --->  Linking service  --- HTTP call --->     (external)
                 (Avro)             - validates message
                                    - calls partner linking service
                                    - records result in PostgreSQL
                                    - exposes its own endpoints
                                    - failures -> retry / dead-letter topic (TBD)
```

Hosting is on AWS; the compute service is not chosen (DEC-01). Messages are Avro (DEC-04), with a schema
registry still to be chosen (DEC-05). Java 21 now, Java 25 possibly later (DEC-06, DEC-07).

### 3. Objectives

1. Every valid message leads to exactly one correct call to the partner linking service and one correct record.
2. Invalid messages are rejected with a clear outcome and never reach the partner linking service.
3. Failures of the partner linking service, Kafka or the database do not lose or duplicate messages.
4. Message schemas can change without breaking the service (schema compatibility).
5. The service meets agreed throughput, latency and availability targets (`TBD`).
6. No secrets leak through logs, reports or the repository.
7. Tests run automatically in CI and give a clear pass or fail on every change.

### 4. Scope

**In scope**

- Kafka consumption, deserialization and offset handling
- Message validation rules
- Calls to the partner linking service: request mapping, authentication, response handling, timeouts, retries
- PostgreSQL records written by the service
- The service's own HTTP endpoints (including health checks)
- Error handling: retry and dead-letter topics, idempotency, poison messages
- Avro schemas and their compatibility
- Configuration per environment (local, dev, test)
- Non-functional: performance, resilience, security, observability

**Out of scope**

- Testing the partner linking service itself (it is stubbed or treated as a dependency)
- Testing AWS managed services themselves (MSK, RDS, etc.), beyond our configuration of them
- Systems that produce messages upstream, other than agreeing the message contract with them

### 5. Test levels

| Level | What it proves | Owner | Tools | Where it runs |
|---|---|---|---|---|
| Unit | Validation rules, mapping from message to partner request, error decisions, in isolation | Developers | JUnit 5, Mockito (in the service repository) | Every build |
| Component | The service as a whole with Kafka, PostgreSQL and the partner linking service replaced by test containers or stubs | Developers | Spring Boot test, Testcontainers (Kafka, PostgreSQL) or embedded Kafka, WireMock | Every build |
| Contract | The Avro message schema, and the request/response agreed with the partner linking service, have not changed in a breaking way | Developers + QA | Avro schema compatibility checks, registry compatibility rules (SR-05), contract tests against the partner API spec (`TBD`) | Every build |
| Integration | The framework can reach Kafka and PostgreSQL in an environment; settings are right | QA | This framework, `@infra` features | Local (Podman), dev, test |
| End-to-end | Message on the topic leads to the right partner call and database record, through the deployed service | QA | This framework, `@service` features, partner linking stub | Local, dev, test |
| Non-functional | Performance, resilience, security | QA + DevOps | Load tool (`TBD`: e.g. Gatling, k6 or a Karate-driven producer), fault injection, security scans | Test environment |
| User acceptance | The behaviour matches what the business and client expect | Product owner / client | Agreed scenarios, test reports | Test environment |

**Test pyramid:** most checks at unit and component level (fast, run on every change); a smaller set of
end-to-end scenarios in this framework covering the main flows and failure paths; a few non-functional runs.

### 6. Test types and approach

#### 6.1 Functional

- **Happy path:** each message type (e.g. CREATE, UPDATE, DELETE, `TBD`) produces the expected partner call and record.
- **Validation:** each rule has a passing and failing case: missing mandatory field, wrong format, unknown
  enum value, out-of-range values, field length limits. Boundary values are tested on both sides.
- **Mapping:** every field of the partner request is checked against the source message.
- **Endpoints:** status codes, response bodies and errors of the service's own endpoints.

#### 6.2 Messaging behaviour

- **At-least-once delivery and idempotency:** the same message delivered twice leads to one partner call and one
  record (duplicate detection by message id).
- **Ordering:** if order matters per key (`TBD`), messages for the same key are processed in order.
- **Poison messages:** a message that cannot be deserialized does not block the partition; it goes to the
  dead-letter topic (`TBD`) and the next message is processed.
- **Retry:** temporary failures are retried with back-off, up to a limit; then the message goes to the
  dead-letter topic.
- **Offsets:** after a service restart, processing resumes without losing or re-processing committed messages.
- **Consumer scaling:** with more than one instance, each message is processed by one instance only.

#### 6.3 Schema and contract

- Messages that follow the agreed Avro schema are accepted; others are refused.
- Schema changes are checked against the compatibility rule (SR-05) before release.
- Old and new schema versions are both processed during a change-over, as the compatibility rule promises.
- The partner linking request and response follow the agreed API definition (`TBD`).

#### 6.4 Resilience

| Fault | Expected behaviour | How it is simulated |
|---|---|---|
| Partner linking service returns 5xx | Retry, then dead-letter; no record marked done | Stub returns 500 |
| Partner linking service times out | Same as above, within the configured timeout | Stub delays its answer |
| Partner linking service returns 4xx (bad request) | No retry; message to dead-letter with the reason | Stub returns 400 |
| Database unavailable | No offset committed; processing resumes when the database is back | Stop PostgreSQL container |
| Kafka broker restart | Consumer reconnects and continues | Restart Kafka container |
| Service restart mid-processing | No message lost; duplicates handled by idempotency | Stop and start the service |

The partner linking stub (`mocks/eu-linking-stub.feature`) will be extended with switchable failure modes for these.

#### 6.5 Performance

Targets are `TBD` with the client. Proposed measures:

- Throughput: messages per second processed at steady state.
- Latency: time from message on the topic to partner call, p50 / p95 / p99.
- Consumer lag under load, and the time to catch up after a backlog.
- Behaviour when the partner linking service is slow (back-pressure, no memory growth).

Runs: a baseline, a load test at expected peak, a stress test above peak, and a soak test of several hours.

#### 6.6 Security

- Kafka: connection uses the agreed security (TLS, SASL or MSK IAM, KAF-02/03); unauthenticated clients are refused.
- Partner linking service: credentials are sent as agreed (HTTP-03) and never logged.
- Secrets: none in the repository, logs or test reports (SEC-01 to SEC-04, RUN-05).
- Dependencies: vulnerability scanning in CI (`TBD`: e.g. OWASP Dependency-Check, Dependabot).
- Endpoints: authentication and authorisation, if the endpoints are not internal only (`TBD`).
- Personal data in messages (`TBD`): masked in logs; test data contains no real personal data.

#### 6.7 Observability

- Health and readiness endpoints reflect the state of Kafka, database and the partner linking service.
- Logs carry the message id so one message can be traced end to end.
- Metrics (`TBD`): messages processed, failed, retried, dead-lettered; consumer lag; partner call latency.

#### 6.8 Regression and upgrades

- The full automated suite runs on every merge to the main branch.
- A Java 25 / Spring 7 / Jackson 3 upgrade (DEC-07) needs a full regression run, including serialization
  checks, because Jackson 3 changes JSON handling.
- If the build tool changes (DEC-03), the suite is re-run unchanged to show nothing was lost.

### 7. Test environments

| Environment | Purpose | Kafka | PostgreSQL | Partner linking service | Data |
|---|---|---|---|---|---|
| Developer machine | Unit and component tests | Testcontainers / embedded | Testcontainers | WireMock | Generated |
| Local (Podman) | Framework, integration, end-to-end | `compose.yaml` | `compose.yaml` | Karate stub | Generated per run |
| Dev (AWS) | Integration and end-to-end after deploy | MSK (`TBD`) | `TBD` | Stub (`TBD`) | Generated per run |
| Test (AWS) | Full regression, non-functional, UAT | MSK (`TBD`) | `TBD` | Stub or partner test instance (`TBD`) | Generated + agreed data sets |

Environment settings are in `src/test/resources/config/<env>.json`, chosen with `-Dkarate.env`.

### 8. Test data

- Each test creates its own data with a unique message id (RUN-02), so tests do not depend on each other or
  on run order.
- Messages are built from the agreed Avro schema; invalid messages are built by changing one field at a time.
- No real personal data. Synthetic values only.
- Clean-up: where allowed (DB-10), tests delete what they created; otherwise data is tagged with the run id.
- Reference data that the service needs (`TBD`) is loaded by a setup script per environment.

### 9. Tools

| Purpose | Tool |
|---|---|
| End-to-end and integration tests | Karate 1.4.1 (this framework) |
| Kafka access | kafka-clients 3.7.1, wrapped in `KafkaClient` |
| Message format | Apache Avro 1.12; registry serializer once DEC-05 is decided |
| Database checks | PostgreSQL JDBC driver, wrapped in `DbClient` |
| Partner linking service stub | Karate mock server |
| Local infrastructure | Podman (`compose.yaml`) |
| Unit and component tests | JUnit 5, Mockito, Testcontainers, WireMock (service repository) |
| Build | Gradle today; Maven or Gradle per DEC-03 |
| CI | `TBD` |
| Performance | `TBD` |
| Defect tracking | Jira (project key to confirm) |

### 10. Entry and exit criteria

**Entry criteria for a test phase**

- Requirements or acceptance criteria for the feature are agreed.
- The build passes unit and component tests.
- The environment is available and its settings are complete (the framework stops if not, CFG-SRC-06).
- Test data and stubs needed for the feature are ready.

**Exit criteria for a release**

- All planned end-to-end scenarios for the release have been run.
- 100% of critical and high-priority scenarios pass; no open critical or high defects.
- Medium and low defects are reviewed and accepted by the product owner.
- Unit test line coverage of the service at or above the agreed level (`TBD`, proposed 80%).
- Non-functional targets met, or deviations accepted.
- Test summary report published.

**Suspension:** testing stops if an environment is unusable, or if a blocking defect stops the main flow;
it resumes once that is fixed.

### 11. Defect management

| Severity | Meaning | Example |
|---|---|---|
| Critical | Messages lost or duplicated, or the service is down | A valid message never reaches the partner linking service |
| High | A main flow is wrong, no workaround | Wrong field sent to the partner linking service |
| Medium | Wrong behaviour with a workaround, or an edge case | Wrong error text in a dead-letter record |
| Low | Cosmetic or documentation | Log message misspelt |

Each defect records: environment, message id, steps or feature file, expected and actual result, and the
Karate report or logs (with secrets removed).

### 12. Automation and CI

- Every change: unit, component and contract tests, plus the framework checks (`./gradlew apiTest`, against the deployed service).
- After each deploy to dev: `@infra` and `@service` features against dev.
- Nightly or before release: full regression on test, including resilience scenarios.
- Reports: Karate HTML report published as a CI artefact; failures shown in the pipeline.
- Secrets in CI come from the CI secret store as environment variables, never from the repository.

### 13. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| AWS compute service and MSK not decided (DEC-01, DEC-02) | Dev and test environments cannot be set up | Test locally with Podman first; keep settings per environment |
| Schema registry not chosen (DEC-05) | Test messages may not be readable by the service | Plain Avro for now; switch serializer when decided |
| Partner linking API not defined | Stub and mapping tests are guesses | Agree the API contract early; stub based on it |
| No partner linking test instance | Cannot test against the real service | Rely on stub and contract tests; one agreed check against the real service if possible |
| Access to GitHub and AWS late (TASK-01, TASK-02) | Delays all environment testing | Raise access requests first |
| Java 25 upgrade (DEC-07) | Regressions from Spring 7 / Jackson 3 | Full regression before switching |
| Shared topics and database between testers | Flaky tests | Unique ids per run; one thread per run |

### 14. Roles and responsibilities

| Role | Responsibilities |
|---|---|
| Developers | Unit, component and contract tests; fix defects; keep the build green |
| QA / test engineer | This framework; integration, end-to-end, resilience and regression tests; test reports |
| DevOps | Environments, CI pipeline, secrets, AWS access |
| Product owner / client | Acceptance criteria, priorities, UAT sign-off, non-functional targets |

Names `TBD`.

---

## Part B: Test plan

### 15. Phases

| Phase | Goal | Depends on | Status |
|---|---|---|---|
| 0. Access and setup | GitHub and AWS access (TASK-01, TASK-02); Podman with Kafka and PostgreSQL (TASK-04) | Access requests | In progress |
| 1. Test framework | Config, Kafka, Avro, database, partner linking stub (Appendix B of the requirements) | Phase 0 | Done; `@infra` not yet run against real Kafka/PostgreSQL |
| 2. Service skeleton | Basic service with endpoints, Kafka consumer, validation (TASK-03); first end-to-end scenarios | Phase 1, agreed schema | Not started |
| 3. Full functional | All scenarios in section 16 automated and passing locally | Phase 2, partner API contract | Not started |
| 4. AWS environments | Same suite against dev and test; CI pipeline | DEC-01, DEC-02, DEC-05 | Not started |
| 5. Non-functional | Performance, resilience, security runs | Phase 4, targets agreed | Not started |
| 6. UAT and release | Acceptance with the client; release sign-off | Phase 5 | Not started |
| Later. Java 25 | Full regression on Java 25 / Spring 7 / Jackson 3 | DEC-07 | Not planned yet |

Dates `TBD`.

### 16. Test scenarios

Priority: **C** critical, **H** high, **M** medium. Status: **Automated** (in this framework and passing),
**Written** (feature exists, waits for infrastructure or the service), **Planned**.

#### 16.1 Framework and environment

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-FW-01 | Environment settings load; missing or TBD values stop the run with their names | H | framework | Automated (`config.feature`) |
| TS-FW-02 | Kafka client settings built for PLAINTEXT, SASL/SCRAM, MSK IAM; secrets hidden | H | framework | Automated (`config.feature`) |
| TS-FW-03 | Avro message round trip; message breaking the schema refused | H | framework | Automated (`avro.feature`) |
| TS-FW-04 | Partner linking stub answers and records calls | H | framework | Automated (`eu-linking-stub.feature`) |
| TS-ENV-01 | Avro message sent to the input topic can be read back | C | @infra | Written (`kafka.feature`) |
| TS-ENV-02 | Database answers a query | C | @infra | Written (`postgres.feature`) |

#### 16.2 Message processing

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-MSG-01 | Valid message leads to one partner linking call and one database record | C | @service | Written (`consume-and-link.feature`) |
| TS-MSG-02 | Each message type (CREATE / UPDATE / DELETE, `TBD`) handled as specified | C | @service | Planned |
| TS-MSG-03 | Every field of the partner request matches the source message | H | @service | Planned |
| TS-MSG-04 | Same message delivered twice: one partner call, one record | C | @service | Planned |
| TS-MSG-05 | Messages with the same key processed in order (if required) | H | @service | Planned |
| TS-MSG-06 | Burst of messages: all processed, none lost | H | @service | Planned |

#### 16.3 Validation

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-VAL-01 | Missing mandatory field: rejected, no partner call, reason recorded | C | @service | Planned |
| TS-VAL-02 | Invalid format or value (dates, references, enums): rejected | H | @service | Planned |
| TS-VAL-03 | Boundary values (lengths, ranges) accepted on the edge, rejected beyond | M | @service | Planned |
| TS-VAL-04 | Message that cannot be deserialized: to dead-letter, next message still processed | C | @service | Planned |

#### 16.4 Partner linking service interaction

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-PL-01 | Successful response stored as expected | C | @service | Planned |
| TS-PL-02 | 5xx: retried, then dead-letter after the limit | C | @service | Planned |
| TS-PL-03 | Timeout: retried within the configured timeout | H | @service | Planned |
| TS-PL-04 | 4xx: not retried; dead-letter with reason | H | @service | Planned |
| TS-PL-05 | Authentication sent as agreed; never logged | H | @service | Planned |

#### 16.5 Endpoints and operations

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-API-01 | Health / readiness endpoints report Kafka, database and partner linking status | H | @service | Planned |
| TS-API-02 | Each of the service's own endpoints: success and error responses (`TBD`) | H | @service | Planned |
| TS-OPS-01 | Service restart: no message lost, processing resumes | C | @service | Planned |
| TS-OPS-02 | Database outage and recovery: no offset committed while down | C | @service | Planned |
| TS-OPS-03 | Logs carry the message id; no secrets or personal data | H | @service | Planned |

#### 16.6 Schema

| ID | Scenario | Priority | Tag | Status |
|---|---|---|---|---|
| TS-SCH-01 | New compatible schema version accepted alongside the old one | H | @service | Planned (after DEC-05) |
| TS-SCH-02 | Incompatible schema change caught before release | H | contract | Planned (after DEC-05) |

#### 16.7 Non-functional

| ID | Scenario | Priority | Status |
|---|---|---|---|
| TS-NFR-01 | Throughput and latency at expected peak (targets `TBD`) | H | Planned |
| TS-NFR-02 | Stress above peak; recovery of consumer lag | M | Planned |
| TS-NFR-03 | Soak test for several hours: no memory growth, stable lag | M | Planned |
| TS-NFR-04 | Kafka connection refused without valid credentials | H | Planned |
| TS-NFR-05 | Dependency vulnerability scan has no high findings | H | Planned |

### 17. Traceability

| Requirement / decision | Covered by |
|---|---|
| CFG-SRC-01 to 06 | TS-FW-01 |
| KAF-01 to KAF-08, PRJ-04 | TS-FW-02, TS-ENV-01, TS-NFR-04 |
| DEC-04, PRJ-03 | TS-FW-03, TS-ENV-01, TS-VAL-04 |
| DEC-05, SR-01 to SR-06 | TS-SCH-01, TS-SCH-02 |
| DB-01 to DB-10 | TS-ENV-02, TS-MSG-01, TS-OPS-02 |
| HTTP-01 to HTTP-05, PRJ-01, PRJ-02 | TS-FW-04, TS-PL-01 to 05, TS-API-01, TS-API-02 |
| RUN-02, RUN-05, SEC-01 to SEC-04 | TS-MSG-04, TS-PL-05, TS-OPS-03 |
| DEC-06, DEC-07, PRJ-06 | Regression run (section 6.8) |
| DEC-08, PRJ-05 | Local environment (section 7), TS-ENV-01, TS-ENV-02 |

### 18. Deliverables

- This document, kept up to date
- Automated suite in this repository, with feature files per scenario ID
- Karate HTML reports per run (CI artefacts)
- Defect reports in Jira (`TBD`)
- Test summary report per release: scenarios run, passed, failed, open defects, non-functional results

### 19. Open points for this plan

1. Non-functional targets: throughput, latency, availability (TS-NFR-01).
2. Message types, validation rules and the dead-letter / retry design (sections 6.1, 6.2).
3. Partner linking API definition, and whether a real partner test instance exists (TS-PL-*).
4. CI tool, performance tool and defect tracker.
5. Coverage target for unit tests.
6. Names for the roles in section 14 and dates for the phases in section 15.
