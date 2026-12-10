@api
Feature: POST /transactions - process a new transaction (contract v1.7)
  Requests are validated against the v1.7 contract YAML and the unit block composition is checked.
  202 = accepted for asynchronous processing.
  Signatures are part of the contract but not checked in dev yet: those scenarios are tagged @signature
  and left out of the default run (run them with -Dkarate.tags=@signature).

  Background:
    * url baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    # a valid partner-initiated transaction (as in the service's unit tests) with a new identifier
    * def tx = read('classpath:data/transaction.json')
    * set tx.transactionIdentifier = 'EU' + (100000 + Math.floor(Math.random() * 900000))

  Scenario: a valid transaction is accepted
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    And match response == '#object'

  @idempotency
  Scenario: sending the same request again with the same key replays the first answer
    * def key = uuid()
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    * def firstResponse = response

    # same key, same body: the original response, marked as a replay
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    And match response == firstResponse
    And match karate.response.header('Idempotency-Replay') == 'true'

  @idempotency
  Scenario: reusing a key with a different body is a conflict (409)
    * def key = uuid()
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202

    * set tx.transactionIdentifier = 'EU' + (100000 + Math.floor(Math.random() * 900000))
    * def changed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers changed.headers
    And header Idempotency-Key = key
    And request changed.body
    When method post
    Then status 409

  Scenario: a request without Idempotency-Key is rejected
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And request signed.body
    When method post
    Then status 400

  Scenario Outline: an Idempotency-Key longer than 36 characters is rejected
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = '<key>'
    And request signed.body
    When method post
    Then status 400

    Examples:
      | key                                   |
      | 0123456789abcdef0123456789abcdef01234 |

  Scenario Outline: a transaction that breaks the schema is rejected - <case>
    * def tx = karate.merge(tx, <change>)
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
    * checkError(response, '<errorField>', '')

    Examples:
      | case                    | change                                 | errorField            |
      | unknown transactionType | { transactionType: 'not-a-real-type' } |                       |
      | missing unitBlocks      | { unitBlocks: null }                   | unitBlocks            |
      | missing transactionId   | { transactionIdentifier: null }        | transactionIdentifier |

  # VAL-04: unit block composition. Each block needs unitType, unitSerialBlockStart, unitSerialBlockEnd, total,
  # originalCommitPeriod and applicableCommitPeriod. start, end and total > 0; end >= start;
  # total = end - start + 1; unitType a supported unit type (e.g. EUA); no duplicate or overlapping blocks.
  # Commitment periods must be positive (the service's own tests reject applicableCommitPeriod -1);
  # their other rules are still TODO in the requirement.
  Scenario Outline: a badly composed unit block is rejected (VAL-04) - <case>
    * def block = tx.unitBlocks[0]
    # cells start with list(...) so Karate evaluates them; a cell starting with [ is read as JSON text
    * def list = function(){ return Array.prototype.slice.call(arguments) }
    * def without = function(o, field){ return karate.filterKeys(o, karate.filter(karate.keysOf(o), function(k){ return k != field })) }
    * set tx.unitBlocks = <blocks>
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
    # errorField: the field named in errors[]; errorText: the text documented in the requirement.
    # Logged as a warning if missing; -DstrictErrorChecks=true makes it a failure.
    * checkError(response, '<errorField>', '<errorText>')

    Examples:
      | case                            | blocks                                                                                                            | errorField                           | errorText                                                                |
      | no unit blocks                  | list()                                                                                                            | unitBlocks                           |                                                                          |
      | missing unitType                | list(without(block, 'unitType'))                                                                                  | unitBlocks[0].unitType               |                                                                          |
      | missing unitSerialBlockStart    | list(without(block, 'unitSerialBlockStart'))                                                                      | unitBlocks[0].unitSerialBlockStart   |                                                                          |
      | missing unitSerialBlockEnd      | list(without(block, 'unitSerialBlockEnd'))                                                                        | unitBlocks[0].unitSerialBlockEnd     |                                                                          |
      | missing total                   | list(without(block, 'total'))                                                                                     | unitBlocks[0].total                  |                                                                          |
      | missing originalCommitPeriod    | list(without(block, 'originalCommitPeriod'))                                                                      | unitBlocks[0].originalCommitPeriod   |                                                                          |
      | missing applicableCommitPeriod  | list(without(block, 'applicableCommitPeriod'))                                                                    | unitBlocks[0].applicableCommitPeriod |                                                                          |
      | applicableCommitPeriod negative | list(karate.merge(block, { applicableCommitPeriod: -1 }))                                                         | unitBlocks[0].applicableCommitPeriod |                                                                          |
      | originalCommitPeriod negative   | list(karate.merge(block, { originalCommitPeriod: -1 }))                                                           | unitBlocks[0].originalCommitPeriod   |                                                                          |
      | start is zero                   | list(karate.merge(block, { unitSerialBlockStart: 0, unitSerialBlockEnd: 99, total: 100 }))                        |                                      | unitSerialBlockStart must be greater than zero                           |
      | start is negative               | list(karate.merge(block, { unitSerialBlockStart: -10, unitSerialBlockEnd: 89, total: 100 }))                      |                                      | unitSerialBlockStart must be greater than zero                           |
      | total is zero                   | list(karate.merge(block, { total: 0 }))                                                                           |                                      |                                                                          |
      | end before start                | list(karate.merge(block, { unitSerialBlockStart: 777556500, unitSerialBlockEnd: 777555000 }))                     |                                      | unitSerialBlockEnd must be greater than or equal to unitSerialBlockStart |
      | total one too low               | list(karate.merge(block, { total: 1500 }))                                                                        |                                      | total must equal                                                         |
      | total one too high              | list(karate.merge(block, { total: 1502 }))                                                                        |                                      | total must equal                                                         |
      | unsupported unitType            | list(karate.merge(block, { unitType: 'XYZ' }))                                                                    |                                      |                                                                          |
      | duplicate blocks                | list(block, block)                                                                                                |                                      | Duplicate unit block                                                     |
      | overlapping blocks              | list(block, karate.merge(block, { unitSerialBlockStart: 777556000, unitSerialBlockEnd: 777557000, total: 1001 })) |                                      | Overlapping unit serial blocks                                           |
      | overlap of one serial           | list(block, karate.merge(block, { unitSerialBlockStart: 777556500, unitSerialBlockEnd: 777557000, total: 501 }))  |                                      |                                                                          |

  Scenario Outline: a well-composed unit block is accepted (VAL-04) - <case>
    * def block = tx.unitBlocks[0]
    # cells start with list(...) so Karate evaluates them; a cell starting with [ is read as JSON text
    * def list = function(){ return Array.prototype.slice.call(arguments) }
    * set tx.unitBlocks = <blocks>
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202

    Examples:
      | case                  | blocks                                                                                                       |
      | single serial number  | list(karate.merge(block, { unitSerialBlockStart: 777555000, unitSerialBlockEnd: 777555000, total: 1 }))          |
      | adjacent blocks       | list(block, karate.merge(block, { unitSerialBlockStart: 777556501, unitSerialBlockEnd: 777557000, total: 500 })) |

  @signature
  Scenario: the response is signed and its Content-Digest matches the body
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    And match karate.response.header('Signature-Input') contains '("@method" "@path" "content-digest")'
    And match karate.response.header('Signature-Input') contains 'alg="ed25519"'
    And match karate.response.header('Signature') == '#regex sig1=:.+:'
    And match karate.response.header('Content-Digest') == HttpSigner.contentDigest(responseBytes ? new java.lang.String(responseBytes, 'UTF-8') : '')

  @signature
  Scenario Outline: an unsigned request is rejected - missing <missing>
    * def signed = signer.sign('POST', '/transactions', tx)
    # keep every header except the one under test
    * def keep = karate.filter(karate.keysOf(signed.headers), function(k){ return k != '<missing>' })
    * def headersToSend = karate.filterKeys(signed.headers, keep)
    Given path 'transactions'
    And headers headersToSend
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400

    Examples:
      | missing         |
      | Signature       |
      | Signature-Input |
      | Content-Digest  |

  @signature
  Scenario: a signature created outside the 300-second window is rejected
    * def created = Math.floor(java.lang.System.currentTimeMillis() / 1000) - 600
    * def signed = signer.signAt('POST', '/transactions', tx, created)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
