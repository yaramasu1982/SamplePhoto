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
build.gradle                               Karate dependency, test and apiTest tasks
src/test/java/karate/
  KarateRunner.java                        runs the features, writes the report
  support/HttpSigner.java                  signs requests (Content-Digest + Signature headers)
src/test/resources/
  karate-config.js                         loads config/<env>.json; a few -D overrides
  config/local.json                        base URL, signing settings, test account ids
  data/reconciliation*.json                reconciliation and outcome bodies (placeholders until the schema is agreed)
  data/transaction.json                    a valid partner-initiated transaction (unit block = VAL-04 example)
  features/api/api-docs.feature            API definition lists the expected operations
  features/api/transactions.feature        POST /transactions: accepted, idempotency, schema, unit blocks, signatures
  features/api/callbacks.feature           POST /transactions/{id}/response: outcome stored, outcome validation
  features/api/accounts.feature            GET /acquiring-accounts/{id}: known and unknown
  features/api/reconciliations.feature     POST /reconciliations: accepted, VAL-05 checks, idempotency  (@reconciliation)
  features/api/reconciliation-callbacks.feature  POST /reconciliation/{id}/response: stored, unknown id, id mismatch (@reconciliation)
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
| `@reconciliation` | reconciliations and their outcome callbacks | **no**: the v1.7 reconciliation schema is not agreed yet, so the bodies are placeholders |

## Run

Needs Java 21. The API tests also need the linking service running on `http://localhost:8080`.

**`./gradlew clean build` does not need the service.** It compiles the tests and runs any tests that
need no service (none yet), so it passes on a pipeline whether the service is up or not.
The API tests run only in their own task, `apiTest`:

| What | Command |
|---|---|
| Build, no service needed (pipeline) | `./gradlew clean build` |
| API tests (everything except `@signature`) | `./gradlew apiTest` |
| Signature tests only | `./gradlew apiTest -Dkarate.tags=@signature` |
| Reconciliation tests | `./gradlew apiTest "-Dkarate.tags=@reconciliation ~@signature"` |
| Everything | `./gradlew apiTest -Dkarate.tags=~@ignore` |
| Another URL | `./gradlew apiTest -DLINKING_SERVICE_BASE_URL=http://host:port` |
| Service not checking signatures | `./gradlew apiTest -DLINKING_SIGNING_MODE=none` |
| Error checks as failures, not warnings | `./gradlew apiTest -DstrictErrorChecks=true` |
| Signing key the service trusts | set the environment variable `LINKING_SIGNING_KEY_PATH` (Ed25519 private key, PKCS#8 PEM) |

### Before running `apiTest`

1. Start Kafka with the service's `docker-compose.yaml` (the service needs it; the API tests do not call Kafka).
2. Start the linking service (in IntelliJ: `LinkingserviceApplication`) and wait until it has started.
3. Run `./gradlew apiTest`. It calls the service on `http://localhost:8080` (`baseUrl` in `config/local.json`).

If nothing answers at the base URL, `apiTest` stops at once with
`The linking service is not reachable at http://localhost:8080 ...` instead of failing every scenario.
On a pipeline, run `apiTest` as its own stage, after the service is deployed.

In IntelliJ, the green run arrow on `KarateRunner` still works: it names the runner
(`test --tests karate.KarateRunner`), and a run that names it runs the API tests.

Report: `build/karate-reports/karate-summary.html`. The console prints its link at the end of each run
(`Karate report: file:///...`); Gradle's own test report is `build/reports/tests/apiTest/index.html`.

## Error checks

The service's own unit tests show its 400 body: `{ "code": ..., "errors": [ { "field": ..., "code": ... } ] }`,
with field paths such as `unitBlocks[0].applicableCommitPeriod` or `reasonsForRejection[0].code`.
Rejection tests check that `errors[].field` names the broken field (`errorField` column) and, where the
requirement documents it, the error text (`errorText` column), using `checkError()` from `karate-config.js`.
A mismatch is logged as `WARN error check: ...`; with `-DstrictErrorChecks=true` it fails the test.

## Current state of the dev service

The service's own tests expect **501 Not Implemented** for valid callbacks, because the handlers are not built
yet. So on dev, tests that need a 202 (valid transaction, idempotency, valid callbacks) and the account
lookups fail with 501 until then; the 400 rejection tests can pass now.

## To confirm with the team

- Test account identifiers in `config/local.json` (`testData`); the service's tests use the format `UK-100-1`.
- The `transactionIdentifier` format (the service rejects `UK123` in a callback; its examples use `EU06`, `EU123`).
- Commitment period rules beyond "positive" (`originalCommitPeriod`, `applicableCommitPeriod`): TODO in VAL-04.
- The full list of permitted unit types (only EUA is known).
- When dev will check signatures, and whether `keyid` is expected (v1.7 lists only `created` and `alg`).
- The account identifier format (no format declared in v1.7).
- Allowed values for ETS codes, unit types and transaction types (`data/transaction.json`).

## Next phases

1. **Kafka:** after a 202, check one event on the linking topic (needs topic names and envelope format).
2. **Callbacks:** unknown id (404), path id different from body id, repeated callbacks.
   Reconciliations: written (`@reconciliation`); once the v1.7 schema is agreed, update `data/reconciliation*.json`
   and the expected statuses, then add them to the default run.
3. **More validation cases** from `docs/API-TEST-SCENARIOS.md`.
4. **Other environments** (`config/dev.json`), when AWS is available.

The earlier, larger framework (Kafka, Avro, PostgreSQL, EU stub, API stand-in) is kept on the branch
`claude/import-kafka-karate`.
