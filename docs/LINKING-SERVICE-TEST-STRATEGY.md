# Test Strategy: Linking Service (WP1)

| Item | Value |
|---|---|
| System under test | WP1 Linking Service: the single home-side gateway for linking messages exchanged with the partner system |
| Source | WP1 statement of work (names of organisations and systems replaced by neutral terms) (sections 1–3, 5.1–5.4, 6, 7, Appendices A and B); Figure 1, high-level target architecture |
| API baseline | Proposed OpenAPI 3.1 contract, **v1.6 baseline** (Appendix A) |
| Document status | **Draft v0.2 for team review**: architecture (Figure 1) added. Basic strategy, to be refined |
| Date | 2026-12-07 |

Requirement IDs (FR-, VAL-, NFR-, D-, A-) are the statement of work's own. Section 2.3 is based on
Figure 1 (high-level target architecture). Points still to be confirmed are marked **`TBC`**.

---

## 1. Purpose

This strategy sets out how WP1 will be tested to show that it:

1. Implements every operation of the agreed home–partner OpenAPI contract, in both directions (FR-02, FR-04).
2. Exchanges messages with home-side services only through the agreed Kafka/MSK topics and envelopes (FR-03).
3. Applies all validation inside the WP1 boundary, and nothing outside it (VAL-01 to VAL-09, Appendix B).
4. Is secure, idempotent, traceable, resilient and auditable (FR-05 to FR-08, NFR-01 to NFR-08).
5. Can be tested independently with a partner simulator, and jointly with the partner for interoperability (D6).

It is also the basis for deliverable **D6 Test capability**: partner simulator, automated
contract/security/validation tests, resilience and performance evidence, and interoperability support.

## 2. Scope of testing

### 2.1 In scope

| Area | Covers | Requirements |
|---|---|---|
| API contract | Every inbound and outbound operation in the OpenAPI contract, as client and server | FR-02, FR-04, Appendix A |
| Kafka/MSK integration | Producers, consumers, topics, versioned envelopes, correlation, delivery status | FR-03, FR-05 |
| Validation | Syntactical, contract consistency, functional, unit blocks, reconciliation composition, security, idempotency, outbound parity, failure handling | VAL-01 to VAL-09 |
| Message security | mTLS identity, message signing and verification, digest, replay window, key identifiers and algorithms, key-management integration | VAL-06, NFR-04 |
| Reliability | Retries, timeouts, dead-letter handling, link health, suspend and resume, async acknowledgement and callbacks | FR-06 to FR-08 |
| Audit and observability | Technical audit records, structured logs, metrics, dashboards, alerts | NFR-05, NFR-06 |
| Non-functional | Availability, resilience across failure domains, performance with headroom and failure injection | NFR-01 to NFR-03 |
| Deployment | Infrastructure as Code; same build artefact promoted with configuration-only differences | NFR-07, D3 |
| Interoperability | Joint home–partner testing in the linked test/acceptance environment | Section 1, D6 |

### 2.2 Out of scope (tested by others, or only as a dependency)

- The shared IPsec VPN, partner-network onboarding, the network gateway, core routing and firewalls (only WP1-specific configuration is tested).
- The home-side AWS landing zone, account, shared network and the Kafka/MSK platform itself.
- **Registry business rules (WP3):** account existence and eligibility, holdings and serial numbers,
  trusted lists, transaction delays and approvals, accepted/rejected business outcome, ledger reconciliation.
  WP1 tests only prove that WP1 **does not** make these decisions (section 5.3).
- Partner-side systems and their portals.

### 2.3 Architecture and test boundaries (Figure 1)

```
 Home platform (AWS)                                        Network (existing)          Partner system (external)
 Account reps / Registry admins
        |
 Registry  (existing; UI: WP4/WP5)
        |  holdings, ledger updates, UI APIs
 Cross-border transaction    <--->  Kafka (MSK)  <-- linking events -->  Linking           HTTPS + mTLS     Shared        Partner    Partner linking
 rules service (WP2/WP3)            existing,                            microservice  <-- signed JSON -->  IPsec VPN --> network <---> service (v1.6 API)
        |                           new linking topics                   (WP1, new)         (v1.6)                     gateway             |  (partner internal)
        | rule audit, alerts                                                 | audit, metrics                                      Partner registry
        +------------------------------->  Audit store, monitoring, SIEM and service desk  (existing/extended)
```

**WP1 is the system under test**: the Linking microservice, its new linking topics on MSK, and what it
sends to the audit store, monitoring, SIEM and service desk (all inside the red box in Figure 1).

| Component | Owner / status | Role in WP1 testing |
|---|---|---|
| Linking microservice | WP1, new | **System under test** |
| Kafka (MSK) linking topics | Existing platform, new topics | Real in AWS environments; container locally. Topic and envelope contracts are tested |
| Audit store, monitoring, SIEM, service desk | Existing, extended by WP1 | Real in AWS; tests check audit records, metrics, SIEM events and service desk alerts arrive |
| Cross-border transaction rules service | WP2 specifies, WP3 builds | **Stubbed** in WP1 tests (rules-service stub on Kafka); real only in cross-WP integration testing |
| Registry | Existing; changes in WP4/WP5 | Not called by WP1 directly; only in end-to-end business flows across work packages |
| Shared IPsec VPN, partner-network gateway | Existing, provided dependency | Not tested by WP1; connectivity smoke tests through them in the linked environment |
| Partner linking service (and the partner registry behind it) | Partner organisation, external | **Simulated** by the partner simulator; real only in joint interoperability testing |

What the diagram adds to the test approach:

1. **WP1 talks to Kafka only, never to the rules service or Registry directly** (FR-03). Tests check there are no
   other home-side calls.
2. **The Kafka linking topics are the contract between WP1 and WP3.** Both sides test against the same
   envelope schemas (contract tests), so WP1 can be tested before WP3 is ready.
3. **The partner interface is HTTPS + mTLS with signed JSON (v1.6).** Signing and verification tests use JSON
   payloads; the signature scheme (e.g. JWS) is `TBC` from the API contract.
4. **Audit and monitoring are part of WP1's output**, not just infrastructure: every exchange must produce
   audit records, metrics and, for failures, SIEM events and service desk alerts.
5. **The network path crosses two other organisations** (shared VPN, partner network). Problems on that path
   must be told apart from WP1 defects, so connectivity is checked first in each linked test run.

## 3. Test approach and levels

| Level | Purpose | Main tools (proposed) | Runs |
|---|---|---|---|
| Unit | Validation rules, mapping, envelope building, signing and digest logic in isolation | JUnit 5, Mockito | Every build |
| Component | WP1 service with Kafka, database and partner side replaced by containers or the simulator | Testcontainers (Kafka), WireMock / partner simulator | Every build |
| Contract | Requests and responses match the OpenAPI v1.6 contract in both directions; drift detected | OpenAPI schema validation, generated or contract-checked clients and validators, contract tests in Karate | Every build |
| Integration | WP1 deployed in AWS with real MSK topics, audit store, monitoring, SIEM and service desk; rules service stubbed | Karate + Kafka framework (this repository), rules-service stub | After each deploy |
| Cross-WP system integration | WP1 with the real cross-border transaction rules service (WP3) and Registry changes (WP4/WP5); business flows end to end, partner still simulated | Shared test pack with WP3/WP4/WP5 | When the other work packages are ready |
| End-to-end (simulated partner) | Full inbound and outbound flows, callbacks, delivery status, audit | Karate + partner simulator | After each deploy, nightly |
| Security | mTLS, signatures, digest, replay, key handling, vulnerability testing | Karate negative tests, vulnerability scanning, independent test support | Per release |
| Performance and resilience | Volume and response targets with headroom; failure injection | Load tool `TBC`; fault injection on Kafka, partner simulator, network | Per release |
| Interoperability | Joint home–partner tests over partner network in the linked test/acceptance environment | Agreed joint test pack | Before go-live |
| Operational acceptance | Runbooks, dashboards, alerts, suspend/resume, service handover | Walkthroughs and drills | Before go-live |

**Contract-first:** the v1.6 baseline YAML is the primary test input. Positive and negative test data,
schema checks and the partner simulator's behaviour are all derived from it, so a contract change shows up as
failing tests rather than silent drift (Appendix A.2).

## 4. Key test areas

### 4.1 API contract and bidirectional flows (FR-02, FR-04)

- Each operation in the contract has at least one positive test per direction (home→partner, partner→home).
- Inbound transaction, account-validation and reconciliation messaging are covered, as defined by the API.
- Error responses follow the contract-defined error model.

### 4.2 Kafka/MSK integration (FR-03, FR-05)

- Inbound partner messages are published to the agreed topic with the agreed versioned envelope.
- Outbound messages consumed from home-side topics are sent to the partner correctly.
- Delivery status events are published for each exchange.
- Correlation and business identifiers are carried consistently across HTTP, Kafka, callbacks, delivery
  status and audit records, so one exchange can be traced end to end.

### 4.3 Validation (VAL-01 to VAL-09)

Each rule gets a passing case and at least one failing case, changing one thing at a time:

| ID | Tests |
|---|---|
| VAL-01 Syntactical | Structure, data types, required fields, formats, enumerations, identifier patterns, for inbound and outbound |
| VAL-02 Contract consistency | Path parameters vs headers vs payload identifiers; permitted direction and scheme codes |
| VAL-03 Functional | Field presence, range order, positive values, total calculation, permitted unit types |
| VAL-04 Unit blocks | Unit-block composition, commitment periods, overlap or duplication within a message |
| VAL-05 Reconciliation | Date ordering, totals-entry completeness, duplicate totals, internal arithmetic |
| VAL-06 Security | See 4.4 |
| VAL-07 Idempotency | Same key + same payload: no duplicate Kafka event; same key + different payload: rejected |
| VAL-08 Outbound parity | The same validation applied before anything is sent to the partner |
| VAL-09 Failure handling | Invalid messages rejected with the contract error model, an auditable failure record written, nothing published to business topics |

### 4.4 Message security (VAL-06, NFR-04)

- mTLS: valid client certificate accepted; missing, expired, revoked or wrong-identity certificates refused,
  in both directions (WP1 as server and as client), and through the VPN / partner-network path in the linked environment.
- Signed JSON (v1.6): valid signature accepted; tampered payload, wrong key, unknown key identifier and
  unsupported algorithm refused. Outbound messages from WP1 are signed and verifiable by the partner simulator.
  Signature scheme `TBC` from the contract.
- Messages from the rules service on Kafka are not signed for the partner until WP1 has validated them (VAL-08).
- Digest: mismatched digest refused.
- Replay: message outside the replay window, or a repeated message id, refused.
- Keys and certificates: rotation without downtime; expiry alerts (NFR-06).
- Secrets are never logged; least-privilege IAM checked.
- Vulnerability testing and independent test support (D5).

### 4.5 Reliability and operational control (FR-06 to FR-08)

- Retried messages produce one consistent outcome; no duplicate publication or delivery.
- Asynchronous operations: acknowledgement only after durable storage; business outcome returned separately by callback.
- partner side unavailable, slow or returning errors: retries with back-off, timeouts, then dead-letter.
- Link health monitoring detects loss of the partner link.
- Authorised operations staff can suspend and resume the link with no loss of stored messages.
- Restart of WP1 instances mid-flow: no message lost, no duplicate.

### 4.6 Validation boundary: what WP1 must not do (Appendix B, section 5.3)

Negative-scope tests prove that WP1 passes these to the home-side services instead of deciding them:
account existence and status, holdings and serial-number ownership, transaction windows and delays,
trusted-account rules, approvals or policy restrictions, business accept/reject, the 24-hour business
timeout and lifecycle, and reconciliation outcomes that need ledger or Registry state.

Example: a message for a non-existent account, if valid in format and contract, is **accepted by WP1**
and published, not rejected.

### 4.7 Non-functional (NFR-01 to NFR-08)

| NFR | How it is tested |
|---|---|
| NFR-01 Availability | 24x7 operation outside agreed maintenance; failover tests; availability, RTO and RPO targets (`TBC` through governance) |
| NFR-02 Resilience | Loss of an availability zone or instance; shared technical state for retries, idempotency and correlation survives |
| NFR-03 Performance | Agreed design volume and response targets (`TBC`), with headroom, under failure injection |
| NFR-04 Security | Section 4.4 |
| NFR-05 Audit | Sampled exchanges can be rebuilt and verified from immutable evidence alone |
| NFR-06 Observability | Logs, metrics, dashboards and alerts for traffic, failures, retries, lag, link health, keys/certificates and clock drift; each alert triggered once in test and seen in monitoring, SIEM and as a service desk ticket where defined |
| NFR-07 Deployment | Same artefact deployed to each environment via IaC; only configuration differs |
| NFR-08 Supportability | Runbooks used in drills; test evidence handed over |

## 5. partner simulator (D6)

A partner simulator stands in for the partner linking service until joint testing, and remains for regression after it.

- Implements the partner side of every contract operation, driven by the OpenAPI v1.6 YAML.
- Sends and receives messages over mTLS with signing and digests, like the real partner side.
- Configurable behaviour: success, contract errors, slow responses, timeouts, 5xx, duplicates, out-of-order
  callbacks, invalid signatures.
- Records every exchange so tests can assert what WP1 sent.

The Karate mock server in this repository is the starting point; it will need mTLS, signing and the
full contract before it meets D6.

### 5.1 Rules-service stub

Until WP3 is available, a stub stands in for the cross-border transaction rules service on Kafka:

- Consumes the linking events WP1 publishes and checks their envelope against the agreed schema.
- Publishes outbound requests and business outcomes for WP1, in the agreed envelope, including invalid and
  duplicate ones for negative tests.
- Lets tests assert exactly which events WP1 published, and how many (idempotency, FR-06).

## 6. Environments

| Environment | Purpose | partner side | Kafka |
|---|---|---|---|
| Local / developer | Unit, component, early contract tests | Simulator | Container |
| AWS dev (WP1 linking account) | Integration and end-to-end with the simulator and rules-service stub | Simulator | Home-side MSK (A3, A4) |
| Shared integration (`TBC`) | Cross-WP system integration with the real rules service and Registry changes | Simulator | Home-side MSK |
| Linked test / acceptance | Interoperability with the partner over the shared VPN and the partner network; performance and resilience | Real partner test environment | Home-side MSK |
| Production | Smoke and operational checks only | Real partner | Home-side MSK |

The linked test/acceptance and production environment strategy is still to be agreed (A8). Connectivity
depends on A1, A4 and A5, provided by other teams.

## 7. Test data

- Synthetic data only, generated from the OpenAPI schemas; no real account or holding data.
- A unique correlation id and idempotency key per test, so tests are independent and repeatable.
- Negative data built by changing one field at a time from a valid message.
- Test keys and certificates issued from a test certificate authority, never production keys.

## 8. Entry and exit criteria

**Entry (per test phase):** the contract version to test is fixed; the build passes unit and component
tests; the environment and its dependencies (A1–A6) are available; test data and the simulator are ready.

**Exit (per release):**

- All Must requirements (FR, VAL, NFR) have passing tests, traced in the matrix in section 10.
- No open critical or high defects; others accepted through governance.
- Performance and resilience evidence meets the agreed targets, or deviations are accepted.
- Interoperability tests with the partner passed (before go-live).
- Test evidence pack produced (D6, NFR-08).

## 9. Risks and dependencies

| Risk | Impact on testing | Mitigation |
|---|---|---|
| API baseline (v1.6 baseline), LTS and COP may change (A7) | Tests and simulator rework | Contract-first tests generated from the YAML; record the contract version per test run |
| Partner network / VPN connectivity delivered by others (A1, A5) | Interoperability testing blocked | Plan early; rely on the simulator until then |
| Environment strategy not agreed (A8) | No place for performance and joint tests | Raise through governance now |
| Shared services (SIEM, service desk, key management, CI/CD) not ready (A6) | Security and observability tests blocked | Confirm availability dates; stub where possible |
| Rules service (WP3) not ready, or WP2 rules still changing | Cross-WP integration delayed; envelope mismatches found late | Agree topic and envelope schemas early; contract tests on both sides; rules-service stub |
| Defects on the VPN / partner-network path look like WP1 defects | Time lost in joint testing | Connectivity smoke test before each linked run; agreed triage route with network owners |
| Partner test environment availability and slots | Joint testing delayed | Agree a joint test plan and windows with the partner side |
| NFR targets not yet confirmed (NFR-01, NFR-03) | No pass/fail threshold | Agree targets before performance testing starts |
| Contracted delivery date may already be at risk | Plan may be out of date | Confirm the current milestone dates |

## 10. Traceability (summary)

| Requirement | Test area |
|---|---|
| FR-01 Single gateway | 2.3, 4.4 (only WP1 can reach the partner path; checked in network tests `TBC`) |
| FR-02, FR-04 API and bidirectional flows | 4.1, contract tests |
| FR-03 Kafka integration | 4.2 |
| FR-05 Correlation | 4.2, NFR-05 audit tests |
| FR-06 Idempotency | 4.3 (VAL-07), 4.5 |
| FR-07 Asynchronous handling | 4.5 |
| FR-08 Operational control | 4.5, operational acceptance |
| VAL-01 to VAL-09 | 4.3, 4.4 |
| Appendix B validation boundary | 4.6 |
| NFR-01 to NFR-08 | 4.7 |
| D6 Test capability | Sections 3, 5 and this document |

## 11. Deliverables from testing

- This strategy, then a detailed test plan and test cases per area
- partner simulator and rules-service stub (D6)
- Automated contract, validation, security and Kafka tests in CI (D6)
- Performance and resilience evidence (D6, NFR-03)
- Interoperability test results (D6)
- Test summary report per release, as part of the evidence for service acceptance (D7, NFR-08)

## 12. Open questions for the team

1. Does WP1 have its own data store (for idempotency, correlation and async state), and which one?
2. Agreed volume, response, availability, RTO and RPO targets (NFR-01, NFR-03).
3. Message envelope format on Kafka (JSON, Avro or other), the linking topic list, and who owns the envelope schemas (WP1 or WP3)?
8. Which JSON signature scheme does the v1.6 contract use (e.g. JWS), and where are test keys issued?
9. When will the WP3 rules service be available for cross-WP integration, and in which environment?
10. Which alerts must raise service desk tickets, and which events go to SIEM?
4. Which test tools are approved (performance, security scanning, contract testing)?
5. Who provides independent security testing (D5), and when?
6. Dates and environment for joint home–partner interoperability testing.
7. Current delivery milestones, against the contracted delivery date.
