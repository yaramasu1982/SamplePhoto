@api @reconciliation
Feature: POST /reconciliations - start a reconciliation
  VAL-05: dates in order, totals present and complete, no duplicate totals,
  closingBalance = openingBalance + credited - debited.
  Body fields are placeholders until the v1.7 reconciliation schema is agreed: update data/reconciliation.json.
  Not in the default run: -Dkarate.tags="@reconciliation ~@signature"

  Background:
    * url baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    * def list = function(){ return Array.prototype.slice.call(arguments) }
    * def without = function(o, field){ return karate.filterKeys(o, karate.filter(karate.keysOf(o), function(k){ return k != field })) }
    * def rec = read('classpath:data/reconciliation.json')
    * set rec.reconciliationIdentifier = 'EU' + (100000 + Math.floor(Math.random() * 900000))
    * def t0 = rec.totals[0]
    * def t1 = rec.totals[1]

  Scenario: a valid reconciliation is accepted
    * def signed = signer.sign('POST', '/reconciliations', rec)
    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    And match response == '#object'

  Scenario Outline: an invalid reconciliation is rejected (VAL-05) - <case>
    * def body = <body>
    * def signed = signer.sign('POST', '/reconciliations', body)
    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
    * checkError(response, '<errorField>', '')

    Examples:
      | case                         | body                                                                                        | errorField               |
      | missing reconciliationId     | without(rec, 'reconciliationIdentifier')                                                    | reconciliationIdentifier |
      | missing periodStart          | without(rec, 'periodStart')                                                                 | periodStart              |
      | missing periodEnd            | without(rec, 'periodEnd')                                                                   | periodEnd                |
      | periodEnd before periodStart | karate.merge(rec, { periodStart: rec.periodEnd, periodEnd: rec.periodStart })               | periodEnd                |
      | missing totals               | without(rec, 'totals')                                                                      | totals                   |
      | empty totals                 | karate.merge(rec, { totals: [] })                                                           | totals                   |
      | total without unitType       | karate.merge(rec, { totals: list(without(t0, 'unitType'), t1) })                            | totals[0].unitType       |
      | total without account        | karate.merge(rec, { totals: list(without(t0, 'accountFullIdentifier'), t1) })               | totals[0].accountFullIdentifier |
      | total without closingBalance | karate.merge(rec, { totals: list(without(t0, 'closingBalance'), t1) })                      | totals[0].closingBalance |
      | duplicate totals             | karate.merge(rec, { totals: list(t0, t0) })                                                 | totals                   |
      | totals do not add up         | karate.merge(rec, { totals: list(karate.merge(t0, { closingBalance: 11001 }), t1) })        | totals[0].closingBalance |

  @idempotency
  Scenario: sending the same reconciliation again with the same key replays the first answer
    * def key = uuid()
    * def signed = signer.sign('POST', '/reconciliations', rec)
    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    * def firstResponse = response

    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    And match response == firstResponse
    And match karate.response.header('Idempotency-Replay') == 'true'

  @idempotency
  Scenario: reusing a key with a different reconciliation is a conflict (409)
    * def key = uuid()
    * def signed = signer.sign('POST', '/reconciliations', rec)
    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202

    * set rec.reconciliationIdentifier = 'EU' + (100000 + Math.floor(Math.random() * 900000))
    * def changed = signer.sign('POST', '/reconciliations', rec)
    Given path 'reconciliations'
    And headers changed.headers
    And header Idempotency-Key = key
    And request changed.body
    When method post
    Then status 409

  Scenario Outline: a bad Idempotency-Key is rejected - <case>
    * def signed = signer.sign('POST', '/reconciliations', rec)
    * def keyHeader = <key>
    Given path 'reconciliations'
    And headers signed.headers
    And headers keyHeader
    And request signed.body
    When method post
    Then status 400

    Examples:
      | case             | key                                                         |
      | missing          | {}                                                          |
      | over 36 chars    | ({ 'Idempotency-Key': '0123456789abcdef0123456789abcdef01234' }) |

  @signature
  Scenario Outline: an unsigned reconciliation is rejected - missing <missing>
    * def signed = signer.sign('POST', '/reconciliations', rec)
    * def keep = karate.filter(karate.keysOf(signed.headers), function(k){ return k != '<missing>' })
    Given path 'reconciliations'
    And headers karate.filterKeys(signed.headers, keep)
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400

    Examples:
      | missing         |
      | Signature       |
      | Signature-Input |
      | Content-Digest  |
