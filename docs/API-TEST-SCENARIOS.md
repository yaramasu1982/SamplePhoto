# Linking API: Test Scenarios

| Item | Value |
|---|---|
| API under test | Linking service API, OpenAPI 3.1 (`/v3/api-docs`) |
| Base URL (local) | `http://localhost:8080` (Swagger UI: `http://localhost:8080/swagger-ui/index.html`) |
| Source | Swagger definition on localhost:8080 (2026-12-08); programme-specific terms replaced by neutral ones |
| Status | **Draft v0.1 for review** |

Each endpoint is called on the base URL, e.g. `POST http://localhost:8080/transactions`.

**Common rules from the API definition:**
- POST requests must be signed: `Signature-Input` and `Signature` headers (HTTP Message Signatures, RFC 9421).
- POST requests must carry an `Idempotency-Key` header (client-generated, unique).
- A repeated key within the **7-day** replay period must be answered from the stored record, not processed again (contract amendment 6).
- The server signs its response the same way, for operations that need non-repudiation.
- `POST /transactions` is asynchronous: **202** means accepted for processing.

**Legend:** Priority **C** critical, **H** high, **M** medium. Expected codes marked **TBC** are assumptions to
confirm against the contract. **Auto** names the feature file that already covers the scenario
(`src/test/resources/features/api/`).

---

## 1. API definition

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| API-01 | Definition is published | GET `/v3/api-docs` | 200; `openapi` is 3.1.x | H | api-docs |
| API-02 | All operations are present | Read `paths` in `/v3/api-docs` | Contains `/transactions`, `/transactions/{transactionId}/response`, `/reconciliations`, `/reconciliation/{reconciliationId}/response`, `/acquiring-accounts/{full-identifier}` | H | api-docs |
| API-03 | Definition matches the agreed contract | Compare `/v3/api-docs` with the v1.6 contract YAML | No missing or changed operations, fields or codes | H | – |
| API-04 | Swagger UI loads | Open `/swagger-ui/index.html` | Page loads and lists the operations | M | – |

## 2. POST /transactions: process a new transaction

### 2.1 Happy path

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-01 | Valid transaction accepted | POST a valid body, signed, with a new `Idempotency-Key` | **202** accepted for async processing | C | transactions |
| TX-02 | Response is signed | Same as TX-01 | Response has `Signature` and `Signature-Input` headers; signature verifies with the server's public key | C | transactions (presence only) |
| TX-03 | Transaction is passed on through Kafka | TX-01, then read the linking topic | One event on the agreed topic, with the same `transactionIdentifier` and correlation id | C | – (needs Kafka) |
| TX-04 | Outcome arrives later by callback | TX-01, then wait for the outcome callback | Outcome sent to `/transactions/{transactionId}/response` | H | – |
| TX-05 | Several unit blocks | Body with 2+ non-overlapping unit blocks | 202 | H | – |
| TX-06 | Each unit type | One request per allowed `unitType` (e.g. EUA; others TBC) | 202 for each | M | – |

### 2.2 Idempotency (Idempotency-Key)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-10 | Repeat with same key and body | Send the same request twice with the same key | Second call returns the **same status and body**; only one Kafka event | C | transactions (response) |
| TX-11 | Same key, different body | Reuse a key with a changed body | Rejected, **422** (TBC); nothing published | C | transactions |
| TX-12 | Missing key | Omit `Idempotency-Key` | **400** | C | transactions |
| TX-13 | Empty or malformed key | Key = "" or over the length limit | 400 | M | – |
| TX-14 | Repeat within 7 days | Repeat a request after some hours (or with a clock-shifted test) | Answered from the replay record, not processed again | H | – |
| TX-15 | Repeat after 7 days | Repeat after the retention period | Behaviour as defined by the contract (TBC: processed as new, or rejected) | M | – |
| TX-16 | Concurrent duplicates | Send the same request twice at the same moment | One processed; the other gets the same result or **409** (TBC); one Kafka event | H | – |
| TX-17 | Repeat after a restart | Send, restart the service, repeat | Replay record survives; same answer, no duplicate | H | – |

### 2.3 Signature (RFC 9421)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-20 | Missing `Signature` | Omit the header | **401** or 400 (TBC) | C | transactions |
| TX-21 | Missing `Signature-Input` | Omit the header | 401 or 400 (TBC) | C | transactions |
| TX-22 | Tampered body | Sign, then change one field in the body | Rejected (401 TBC) | C | – |
| TX-23 | Wrong key | Sign with a key the server doesn't trust | Rejected | C | – |
| TX-24 | Unknown `keyid` | `keyid` not registered | Rejected | H | – |
| TX-25 | Unsupported algorithm | `alg` not allowed | Rejected | H | – |
| TX-26 | Digest mismatch | `Content-Digest` doesn't match the body | Rejected | H | – |
| TX-27 | Old signature (replay window) | `created` outside the allowed window | Rejected | H | – |
| TX-28 | Signature for a different path | Sign for `/reconciliations`, send to `/transactions` | Rejected | M | – |

### 2.4 Validation of the body

Valid body fields: `transactionIdentifier`, `transactionExecutionDateTime`, `transactionType`,
`transferringEtsCode`, `transferringAccountFullIdentifier`, `acquiringEtsCode`, `acquiringAccountFullIdentifier`,
`unitBlocks[]` (`unitType`, `unitSerialBlockStart`, `unitSerialBlockEnd`, more TBC).

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-30 | Each mandatory field missing | One request per field, that field removed | 400 with the field named | C | transactions (3 fields) |
| TX-31 | Unknown `transactionType` | `transactionType: "not-a-real-type"` | 400 | H | transactions |
| TX-32 | Bad date-time | `transactionExecutionDateTime` not ISO 8601, or no time zone | 400 | H | – |
| TX-33 | Bad scheme code | `transferringEtsCode` / `acquiringEtsCode` not an allowed scheme code | 400 | H | – |
| TX-34 | Bad account identifier format | Account identifier not matching the pattern (TBC) | 400 | H | – |
| TX-35 | Empty `unitBlocks` | `unitBlocks: []` | 400 | H | – |
| TX-36 | Block end before start | `unitSerialBlockEnd` < `unitSerialBlockStart` | 400 | H | – |
| TX-37 | Negative serial numbers | Negative start or end | 400 | M | – |
| TX-38 | Overlapping blocks | Two blocks whose ranges overlap | 400 (VAL-04) | H | – |
| TX-39 | Duplicate blocks | The same block twice | 400 (VAL-04) | H | – |
| TX-40 | Unknown `unitType` | `unitType: "XYZ"` | 400 | M | – |
| TX-41 | Path, header and body identifiers disagree | Where identifiers appear twice, make them differ | 400 (VAL-02) | H | – |
| TX-42 | Wrong direction for the scheme codes | Scheme code combination not allowed for this direction | 400 (VAL-02) | H | – |
| TX-43 | Extra unknown field | Add a field not in the schema | As contract says (rejected or ignored, TBC) | M | – |
| TX-44 | Not JSON / wrong content type | Malformed JSON, or `Content-Type: text/plain` | 400 / 415 | M | – |
| TX-45 | Field length limits | Strings at and over the maximum length | At max: 202; over: 400 | M | – |

#### 2.5 Validation boundary (the service must not apply business rules)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-50 | Well-formed request for an account that doesn't exist | Valid format, unknown account | **202**: the service passes it on; the business decision is made later by the rules service | H | – |
| TX-51 | Units the account doesn't hold | Valid format, serial numbers not held | 202: rejection comes later via the outcome callback | H | – |

## 3. POST /transactions/{transactionId}/response: transaction outcome callback

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TCB-01 | Valid outcome callback | POST outcome for a known `transactionId`, signed, with key | 200/204 (TBC) | C | callbacks-and-accounts (placeholder body) |
| TCB-02 | Each outcome type | Accepted, rejected and other outcomes (TBC) | Accepted; outcome published to Kafka | H | – |
| TCB-03 | Unknown transactionId | Callback for an id never sent | 404 (TBC) | H | – |
| TCB-04 | `transactionId` in path ≠ body | Path and body ids differ | 400 | H | – |
| TCB-05 | Repeated callback, same key | Send twice with the same key | Same answer; one Kafka event | C | – |
| TCB-06 | Callback missing signature or key | Omit each header | 400 / 401 | C | – |
| TCB-07 | Callback before the transaction | Callback arrives before the transaction is recorded | As contract says (TBC) | M | – |

## 4. POST /reconciliations: start a reconciliation

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| REC-01 | Valid reconciliation | POST a valid body, signed, with key | 202 (TBC) | C | callbacks-and-accounts (placeholder body) |
| REC-02 | Period dates in wrong order | End before start | 400 (VAL-05) | H | – |
| REC-03 | Incomplete totals | Totals entries missing | 400 (VAL-05) | H | – |
| REC-04 | Duplicate totals | The same total twice | 400 (VAL-05) | H | – |
| REC-05 | Totals that don't add up | Internal arithmetic wrong | 400 (VAL-05) | H | – |
| REC-06 | Repeat with same key | Send twice | Same answer, processed once | C | – |
| REC-07 | Missing signature or key | Omit each header | 400 / 401 | C | – |

## 5. POST /reconciliation/{reconciliationId}/response: reconciliation outcome callback

Note: the path is singular (`reconciliation`) while the start endpoint is plural (`reconciliations`).
Worth confirming this is intended in the contract.

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| RCB-01 | Valid outcome callback | POST outcome for a known `reconciliationId` | 200/204 (TBC) | C | callbacks-and-accounts (placeholder body) |
| RCB-02 | Unknown reconciliationId | Id never started | 404 (TBC) | H | – |
| RCB-03 | Path id ≠ body id | Ids differ | 400 | H | – |
| RCB-04 | Repeat with same key | Send twice | Same answer, one Kafka event | C | – |
| RCB-05 | Missing signature or key | Omit each header | 400 / 401 | C | – |

## 6. GET /acquiring-accounts/{full-identifier}: validate account identifier

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| ACC-01 | Known valid account | GET with a known identifier | 200 with account validation result | C | callbacks-and-accounts |
| ACC-02 | Unknown account | GET with an identifier that doesn't exist | 404 (TBC) | H | callbacks-and-accounts |
| ACC-03 | Malformed identifier | Identifier not matching the pattern | 400 | H | – |
| ACC-04 | Special characters | Identifier with `/`, spaces or encoded characters | 400, or handled safely; never a 500 | M | – |
| ACC-05 | Signature on GET (if required) | GET signed / unsigned | As contract says (TBC: GET signs an empty string) | M | – |

## 7. Cross-cutting

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| X-01 | Error responses follow the contract's error model | Trigger 400, 401, 404, 422 | Every error body matches the error schema | H | – |
| X-02 | Correlation | Send a request with a correlation id | Same id in the response, Kafka event, audit record and logs (FR-05) | C | – |
| X-03 | Audit record | Any accepted or rejected request | An audit record is written, including for rejections (VAL-09) | C | – |
| X-04 | No secrets in logs | Run the suite, check logs | No keys, signatures or full payloads with personal data in logs | H | – |
| X-05 | Unknown path or method | GET `/transactions`, POST `/unknown` | 404 / 405, contract error body | M | – |
| X-06 | Large payload | Body over the size limit | 413 or 400; service stays healthy | M | – |
| X-07 | Response time | Single requests under normal load | Within the agreed target (TBC, NFR-03) | M | – |
| X-08 | mTLS (non-local environments) | Call without a client certificate | Connection refused | C | – (not on localhost) |

---

## Summary

| Area | Scenarios | Automated now |
|---|---|---|
| API definition | 4 | 2 |
| POST /transactions | 41 | 9 |
| Transaction callback | 7 | 1 (placeholder body) |
| POST /reconciliations | 7 | 1 (placeholder body) |
| Reconciliation callback | 5 | 1 (placeholder body) |
| GET /acquiring-accounts | 5 | 2 |
| Cross-cutting | 8 | 0 |
| **Total** | **77** | **16** |

**Needed to automate the rest:** request body schemas for the callbacks and reconciliation (Swagger
"Schema" tab), allowed values for scheme codes, unit types and transaction types, the account identifier
pattern, the expected error codes (TBC items), and the server's public key for verifying response signatures.
