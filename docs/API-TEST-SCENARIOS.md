# Linking API: Test Scenarios

| Item | Value |
|---|---|
| API under test | Linking service API, OpenAPI 3.1 (`/v3/api-docs`) |
| Base URL (local) | `http://localhost:8080` (Swagger UI: `http://localhost:8080/swagger-ui/index.html`) |
| Source | Contract YAML v1.7 (proposed), plus the Swagger definition on localhost:8080; programme-specific terms replaced by neutral ones |
| Status | **Draft v0.2 for review** (aligned with v1.7) |

Each endpoint is called on the base URL, e.g. `POST http://localhost:8080/transactions`.

**Common rules from the API definition:**
- POST requests must be signed: `Signature-Input`, `Signature` and `Content-Digest` headers (HTTP Message Signatures, RFC 9421).
  v1.7 profile: components exactly `@method`, `@path`, `content-digest`; parameters `created` (Unix seconds) and
  `alg="ed25519"`; replay window 300 seconds. **The dev service does not check signatures yet**: those
  scenarios are tagged `@signature` and left out of the default run.
- POST requests must carry an `Idempotency-Key` header (client-generated, unique).
- A repeated key within the **7-day** replay period gets the original response with header `Idempotency-Replay: true`;
  the same key with a different request gets **409 Conflict** (v1.7).
- The server signs its response the same way, for operations that need non-repudiation.
- `POST /transactions` is asynchronous: **202** means accepted for processing. Errors: 400, 409, 500.
- The dev service validates every request against the v1.7 schema and checks unit block composition.

**Legend:** Priority **C** critical, **H** high, **M** medium. Expected codes marked **TBC** are assumptions to
confirm against the contract. **Auto** names the feature file that already covers the scenario
(`src/test/resources/features/api/`).

---

## 1. API definition

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| API-01 | Definition is published | GET `/v3/api-docs` | 200; `openapi` is 3.1.x | H | api-docs |
| API-02 | All operations are present | Read `paths` in `/v3/api-docs` | Contains `/transactions`, `/transactions/{transactionId}/response`, `/reconciliations`, `/reconciliation/{reconciliationId}/response`, `/acquiring-accounts/{full-identifier}` | H | api-docs |
| API-03 | Definition matches the agreed contract | Compare `/v3/api-docs` with the v1.7 contract YAML | No missing or changed operations, fields or codes | H | – |
| API-04 | Swagger UI loads | Open `/swagger-ui/index.html` | Page loads and lists the operations | M | – |

## 2. POST /transactions: process a new transaction

### 2.1 Happy path

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-01 | Valid transaction accepted | POST a valid body, signed, with a new `Idempotency-Key` | **202** accepted for async processing | C | transactions |
| TX-02 | Response is signed | Same as TX-01 | Response has `Signature-Input`, `Signature` and `Content-Digest`; digest matches the body; signature verifies with the server's public key | C | transactions `@signature` (headers and digest) |
| TX-03 | Transaction is passed on through Kafka | TX-01, then read the linking topic | One event on the agreed topic, with the same `transactionIdentifier` and correlation id | C | – (needs Kafka) |
| TX-04 | Outcome arrives later by callback | TX-01, then wait for the outcome callback | Outcome sent to `/transactions/{transactionId}/response` | H | – |
| TX-05 | Several unit blocks | Body with 2 adjacent, non-overlapping blocks (second starts at first end + 1) | 202 | H | transactions |
| TX-06 | Each unit type | One request per allowed `unitType` (e.g. EUA; others TBC) | 202 for each | M | – |

### 2.2 Idempotency (Idempotency-Key)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-10 | Repeat with same key and body | Send the same request twice with the same key | Second call returns the **same status and body** and header `Idempotency-Replay: true`; only one Kafka event | C | transactions |
| TX-11 | Same key, different body | Reuse a key with a changed body | **409 Conflict** (v1.7); nothing published | C | transactions |
| TX-12 | Missing key | Omit `Idempotency-Key` | **400** | C | transactions |
| TX-13 | Key over the length limit | Key of 37 characters (maximum 36, from the service's tests) | 400 | M | transactions |
| TX-14 | Repeat within 7 days | Repeat a request after some hours (or with a clock-shifted test) | Answered from the replay record, not processed again | H | – |
| TX-15 | Repeat after 7 days | Repeat after the retention period | Behaviour as defined by the contract (TBC: processed as new, or rejected) | M | – |
| TX-16 | Concurrent duplicates | Send the same request twice at the same moment | One processed; the other gets the same result or **409** (TBC); one Kafka event | H | – |
| TX-17 | Repeat after a restart | Send, restart the service, repeat | Replay record survives; same answer, no duplicate | H | – |

### 2.3 Signature (RFC 9421)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-20 | Missing `Signature` | Omit the header | **400** (v1.7 lists no 401) | C | transactions `@signature` |
| TX-21 | Missing `Signature-Input` | Omit the header | 400 | C | transactions `@signature` |
| TX-22 | Tampered body | Sign, then change one field in the body | Rejected (401 TBC) | C | – |
| TX-23 | Wrong key | Sign with a key the server doesn't trust | Rejected | C | – |
| TX-24 | Unknown `keyid` | `keyid` not registered | Rejected (TBC: v1.7 profile does not list `keyid`) | H | – |
| TX-25 | Unsupported algorithm | `alg` other than `ed25519` | Rejected | H | – |
| TX-26 | Digest mismatch | `Content-Digest` doesn't match the body | Rejected | H | – |
| TX-27 | Old signature (replay window) | `created` 600 s in the past (window is 300 s) | Rejected (400) | H | transactions `@signature` |
| TX-28 | Signature for a different path | Sign for `/reconciliations`, send to `/transactions` | Rejected | M | – |
| TX-29 | Missing `Content-Digest` | Omit the header (required on every signed message) | 400 | H | transactions `@signature` |

### 2.4 Validation of the body

Valid body fields: `transactionIdentifier`, `transactionExecutionDateTime`, `transactionType`,
`transferringEtsCode`, `transferringAccountFullIdentifier`, `acquiringEtsCode`, `acquiringAccountFullIdentifier`,
`unitBlocks[]` with six mandatory fields: `unitType`, `unitSerialBlockStart`, `unitSerialBlockEnd`, `total`,
`originalCommitPeriod`, `applicableCommitPeriod`.

**VAL-04 unit block rules** (unit block requirement): start, end and total greater than zero; end ≥ start;
`total` = end − start + 1; `unitType` a supported unit type (e.g. EUA); no duplicate or overlapping blocks in a
message. Commitment period rules are still **TODO** in the requirement. Documented error messages: "total must equal (unitSerialBlockEnd -
unitSerialBlockStart + 1)" (with expected and received values), "unitSerialBlockEnd must be greater than or equal to
unitSerialBlockStart", "unitSerialBlockStart must be greater than zero", "Duplicate unit block detected",
"Overlapping unit serial blocks detected: <range> overlaps with <range>". The tests check for this text and log a
warning (not a failure) if it is missing, until the error response format is confirmed. Valid example: EUA, 777555000–777556500,
total 1501, commit periods 3 and 3.

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-30 | Each mandatory field missing | One request per field, that field removed | 400; error `field` names it | C | transactions (transactionIdentifier, unitBlocks, and all six block fields) |
| TX-31 | Unknown `transactionType` | `transactionType: "not-a-real-type"` | 400 | H | transactions |
| TX-32 | Bad date-time | `transactionExecutionDateTime` not ISO 8601, or no time zone | 400 | H | – |
| TX-33 | Bad scheme code | `transferringEtsCode` / `acquiringEtsCode` not an allowed scheme code | 400 | H | – |
| TX-35 | Empty `unitBlocks` | `unitBlocks: []` | 400 | H | transactions |
| TX-36 | Block end before start | `unitSerialBlockEnd` < `unitSerialBlockStart` | 400 | H | transactions |
| TX-37 | Values not positive | Start 0, start negative, total 0 | 400 (VAL-04) | H | transactions |
| TX-38 | Overlapping blocks | Two blocks overlapping by many serials, and by exactly one | 400 (VAL-04) | H | transactions |
| TX-39 | Duplicate blocks | The same block twice | 400 (VAL-04) | H | transactions |
| TX-40 | Unknown `unitType` | `unitType: "XYZ"` | 400 (VAL-04) | H | transactions |
| TX-41 | Path, header and body identifiers disagree | Where identifiers appear twice, make them differ | 400 (VAL-02) | H | – |
| TX-42 | Wrong direction for the scheme codes | Scheme code combination not allowed for this direction | 400 (VAL-02) | H | – |
| TX-43 | Extra unknown field | Add a field not in the schema | As contract says (rejected or ignored, TBC) | M | – |
| TX-44 | Not JSON / wrong content type | Malformed JSON, or `Content-Type: text/plain` | 400 / 415 | M | – |
| TX-45 | Field length limits | Strings at and over the maximum length | At max: 202; over: 400 | M | – |
| TX-46 | Block `total` doesn't match the range | Range 777555000–777556500 with total 1500 and 1502 (correct: 1501) | 400 (VAL-04) | H | transactions |
| TX-47 | Block without `total` | Remove `total` from a block | 400 | H | transactions |
| TX-48 | Block of one serial number | start = end, total 1 | 202 | H | transactions |
| TX-52 | Commitment period not positive | `applicableCommitPeriod: -1`, `originalCommitPeriod: -1` | 400; error field `unitBlocks[0].<period>` | H | transactions |
| TX-49 | Commitment period rules | `originalCommitPeriod` / `applicableCommitPeriod` against the business rules of both schemes | TODO in the requirement | M | – |

### 2.5 Validation boundary (the service must not apply business rules)

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TX-50 | Well-formed request for an account that doesn't exist | Valid format, unknown account | **202**: the service passes it on; the business decision is made later by the rules service | H | – |
| TX-51 | Units the account doesn't hold | Valid format, serial numbers not held | 202: rejection comes later via the outcome callback | H | – |

## 3. POST /transactions/{transactionId}/response: transaction outcome callback

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| TCB-01 | Valid outcome callback | POST outcome for a known `transactionId`, signed, with key | **202** "outcome stored", body `TransactionOutcomeResponse` (dev: 501 until built) | C | callbacks |
| TCB-02 | Each outcome type | ACCEPTED, and REJECTED with a reason `{code, timestamp}` | Accepted; outcome published to Kafka | H | callbacks |
| TCB-03 | Unknown transactionId | Callback for an id never sent | 404 | H | – |
| TCB-04 | `transactionId` in path ≠ body | Path and body ids differ | 400 | H | – |
| TCB-05 | Repeated callback, same key | Send twice with the same key | Same answer with `Idempotency-Replay: true`; different body → 409; one Kafka event | C | – |
| TCB-06 | Callback missing signature or key | Omit each header | 400 | C | – |
| TCB-07 | Callback before the transaction | Callback arrives before the transaction is recorded | As contract says (TBC) | M | – |
| TCB-08 | REJECTED without reasons | `reasonsForRejection` absent, null or `[]` | 400; error field `reasonsForRejection` | H | callbacks |
| TCB-09 | Required fields missing | No `transactionIdentifier`; no `transactionStatus` | 400; error field names it | H | callbacks |
| TCB-10 | Malformed transactionIdentifier | `transactionIdentifier: "UK123"` | 400; error field `transactionIdentifier` | H | callbacks |
| TCB-11 | Rejection reason without a code | `reasonsForRejection: [{}]` | 400; error field `reasonsForRejection[0].code` | H | callbacks |
| TCB-12 | Key over the length limit | Key of 37 characters | 400 | M | callbacks |

## 4. POST /reconciliations: start a reconciliation

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| REC-01 | Valid reconciliation | POST a valid body, signed, with key | 202 (TBC; reconciliation changes in v1.7 not agreed yet) | C | reconciliations `@reconciliation` |
| REC-02 | Period dates in wrong order | End before start | 400 (VAL-05) | H | reconciliations `@reconciliation` |
| REC-03 | Incomplete totals | Totals missing or empty, or an entry without `unitType`, `accountFullIdentifier` or `closingBalance` | 400 (VAL-05) | H | reconciliations `@reconciliation` |
| REC-04 | Duplicate totals | The same total twice | 400 (VAL-05) | H | reconciliations `@reconciliation` |
| REC-05 | Totals that don't add up | `closingBalance` ≠ `openingBalance` + `credited` − `debited` | 400 (VAL-05) | H | reconciliations `@reconciliation` |
| REC-06 | Repeat with same key | Send twice | Same answer, processed once | C | reconciliations `@reconciliation` |
| REC-07 | Missing signature or key | Omit each header | 400 / 401 | C | reconciliations `@reconciliation` (key), `@signature` (signature headers) |

## 5. POST /reconciliation/{reconciliationId}/response: reconciliation outcome callback

Note: the path is singular (`reconciliation`) while the start endpoint is plural (`reconciliations`).
Worth confirming this is intended in the contract.

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| RCB-01 | Valid outcome callback | POST outcome for a known `reconciliationId` | 200/204 (TBC) | C | reconciliation-callbacks `@reconciliation` |
| RCB-02 | Unknown reconciliationId | Id never started | 404 (TBC) | H | reconciliation-callbacks `@reconciliation` |
| RCB-03 | Path id ≠ body id | Ids differ | 400 | H | reconciliation-callbacks `@reconciliation` |
| RCB-04 | Repeat with same key | Send twice | Same answer, one Kafka event | C | reconciliation-callbacks `@reconciliation` |
| RCB-05 | Missing signature or key | Omit each header | 400 / 401 | C | reconciliation-callbacks `@reconciliation` (key) |

## 6. GET /acquiring-accounts/{full-identifier}: validate account identifier

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| ACC-01 | Known valid account | GET with a known identifier | 200 with account validation result | C | accounts |
| ACC-02 | Unknown account | GET with an identifier that doesn't exist | 404 (TBC) | H | accounts |
| ACC-04 | Special characters | Identifier with `/`, spaces or encoded characters | 400, or handled safely; never a 500 | M | – |
| ACC-05 | Signature on GET (if required) | GET signed / unsigned | As contract says (TBC: GET signs an empty string) | M | – |

## 7. Cross-cutting

| ID | Scenario | Steps | Expected | Pri | Auto |
|---|---|---|---|---|---|
| X-01 | Error responses follow the contract's error model | Trigger 400, 404, 409 | Every error body matches the error schema (`ErrorCodeDetails` with `field`, `timestamp`) | H | – |
| X-02 | Correlation | Send a request with a correlation id | Same id in the response, Kafka event, audit record and logs (FR-05) | C | – |
| X-03 | Audit record | Any accepted or rejected request | An audit record is written, including for rejections (VAL-09) | C | – |
| X-04 | No secrets in logs | Run the suite, check logs | No keys, signatures or full payloads with personal data in logs | H | – |
| X-05 | Unknown path or method | GET `/transactions`, POST `/unknown` | 404 / 405, contract error body | M | – |
| X-06 | Large payload | Body over the size limit | 413 or 400; service stays healthy | M | – |
| X-07 | Response time | Single requests under normal load | Within the agreed target (TBC, NFR-03) | M | – |
| X-08 | mTLS (non-local environments) | Call without a client certificate | Connection refused | C | – (not on localhost) |

---

## Summary

| Area | Scenarios | In default run | `@signature` (off by default) | `@reconciliation` (off by default) |
|---|---|---|---|---|
| API definition | 4 | 2 | – | – |
| POST /transactions | 46 | 18 | 5 | – |
| Transaction callback | 12 | 7 | – | – |
| POST /reconciliations | 7 | 0 | 1 | 7 |
| Reconciliation callback | 5 | 0 | – | 5 |
| GET /acquiring-accounts | 4 | 2 | – | – |
| Cross-cutting | 8 | 0 | – | – |
| **Total** | **86** | **29** | **6** | **12** |

Removed in v0.2: TX-34 and ACC-03 (account identifier format), as v1.7 declares no format for
`AccountFullIdentifier` yet. Added: TX-29, TX-46, TX-47, TX-48, TX-49, TCB-08. VAL-04 unit block rules added.
Added from the service's own unit tests: TX-52, TCB-09 to TCB-12; error body `{code, errors[{field, code}]}`;
Idempotency-Key at most 36 characters; valid callbacks get 501 on dev until the handler is built.

Added in v0.3: reconciliation scenarios REC-01 to REC-07 and RCB-01 to RCB-05, tagged `@reconciliation` and off by
default; their bodies (`data/reconciliation.json`, `data/reconciliation-outcome.json`) are placeholders until the
v1.7 reconciliation schema is agreed.

**Needed to automate the rest:** the commitment period rules (TODO in VAL-04), the full list of permitted unit types, the
`TransactionOutcomeRequest` and reconciliation schemas, allowed values for scheme codes, unit types and transaction
types, the account identifier format once agreed, and, once dev checks signatures, the key the service trusts and
its public key for verifying response signatures.
