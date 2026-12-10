# SamplePhoto (core framework)

A copy of [test-automation-kafka-karate](https://github.com/yaramasu1982/test-automation-kafka-karate), core framework.

Karate API tests for the linking service. This is the **core** framework: the endpoints on
`http://localhost:8080` (Swagger: `/swagger-ui/index.html`), checked against the agreed contract,
the v1.7 contract YAML: schema validation, unit block composition and idempotency.
Kafka checks are the next phase (see below).

Documents: [docs/API-TEST-SCENARIOS.md](docs/API-TEST-SCENARIOS.md) (scenario list),
[docs/TEST-STRATEGY.md](docs/TEST-STRATEGY.md).

## Layout

```
build.gradle                               Karate dependency, test task
src/test/java/karate/
  KarateRunner.java                        runs the features, writes the report
  support/HttpSigner.java                  signs requests (Content-Digest + Signature headers)
src/test/resources/
  karate-config.js                         loads config/<env>.json; a few -D overrides
  config/local.json                        base URL, signing settings, test account ids
  data/transaction.json                    a valid transaction body (unit block = VAL-04 valid example)
  features/api/api-docs.feature            API definition lists the expected operations
  features/api/transactions.feature        POST /transactions: accepted, idempotency, schema, unit blocks, signatures
  features/api/accounts.feature            GET /acquiring-accounts/{id}: known and unknown
```

## How it works

1. **Config** (`karate-config.js` + `config/local.json`): where to test. Every feature gets `baseUrl`.
2. **Runner** (`KarateRunner.java`): which scenarios run (by tag) and the HTML report.
3. **Signer** (`HttpSigner.java`): every POST body is turned into exact JSON text, hashed into
   `Content-Digest`, and the method, path and digest are signed into `Signature-Input` and `Signature`.
   The body sent must be the text that was signed. v1.7 profile: `created` and `alg="ed25519"`;
   `keyid` is only added if `signing.keyId` is set.
4. **Features**: each scenario builds a body, signs it, adds an `Idempotency-Key`, sends it, and checks
   the status, headers and body. Negative tests break exactly one thing.

## Unit block checks (VAL-04)

Each block needs `unitType`, `unitSerialBlockStart`, `unitSerialBlockEnd`, `total`, `originalCommitPeriod` and
`applicableCommitPeriod`. The tests reject each missing field, values of zero or less, end before start, a total one
too low or too high, an unknown unit type, duplicate blocks and overlapping blocks (including an overlap of one
serial), and accept a one-serial block and two adjacent blocks. Where the requirement documents the error text, the test looks
for it in the response and logs a `WARN documented error not in response` line if it is missing (no failure yet).

Note for Examples tables: a cell that starts with `[` or `{` is read as JSON text, not run as code. That is why
the block cells use `list(...)`.

## Tags

| Tag | Scenarios | Default run |
|---|---|---|
| `@api` | all API features | yes |
| `@idempotency` | replay (`Idempotency-Replay: true`) and key reuse (409) | yes |
| `@signature` | missing signature headers, response signature and digest, 300 s replay window | **no**: the dev service does not check signatures yet |

## Run

Needs Java 21 and the linking service running on `http://localhost:8080`.

| What | Command |
|---|---|
| Default (everything except `@signature`) | `./gradlew test` |
| Signature tests only | `./gradlew test -Dkarate.tags=@signature` |
| Everything | `./gradlew test -Dkarate.tags=~@ignore` |
| Another URL | `./gradlew test -DLINKING_SERVICE_BASE_URL=http://host:port` |
| Service not checking signatures | `./gradlew test -DLINKING_SIGNING_MODE=none` |
| Signing key the service trusts | set the environment variable `LINKING_SIGNING_KEY_PATH` (Ed25519 private key, PKCS#8 PEM) |

Report: `build/karate-reports/karate-summary.html`.

## To confirm with the team

- Test account identifiers in `config/local.json` (`testData`).
- Commitment period rules (`originalCommitPeriod`, `applicableCommitPeriod`): TODO in VAL-04, not tested yet.
- The full list of permitted unit types (only EUA is known).
- When dev will check signatures, and whether `keyid` is expected (v1.7 lists only `created` and `alg`).
- The account identifier format (no format declared in v1.7).
- Allowed values for ETS codes, unit types and transaction types (`data/transaction.json`).

## Next phases

1. **Kafka:** after a 202, check one event on the linking topic (needs topic names and envelope format).
2. **Callbacks:** `TransactionOutcomeRequest` from v1.7 (202 on success, 404 unknown id, REJECTED needs a reason).
   Reconciliations once the v1.7 changes are agreed.
3. **More validation cases** from `docs/API-TEST-SCENARIOS.md`.
4. **Other environments** (`config/dev.json`), when AWS is available.

The earlier, larger framework (Kafka, Avro, PostgreSQL, EU stub, API stand-in) is kept on the branch
`claude/import-kafka-karate`.
