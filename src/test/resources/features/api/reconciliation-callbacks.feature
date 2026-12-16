@api @reconciliation
Feature: POST /reconciliation/{reconciliationId}/response - reconciliation outcome callback
  The path is singular ("reconciliation") while the start endpoint is plural: to confirm with the contract.
  Body fields and success status are placeholders until the schema is agreed: update data/reconciliation-outcome.json.
  Not in the default run: -Dkarate.tags="@reconciliation ~@signature"

  Background:
    * url baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    * def newId = function(){ return 'EU' + (100000 + Math.floor(Math.random() * 900000)) }
    * def outcome = read('classpath:data/reconciliation-outcome.json')

  @ignore @start
  Scenario: start a reconciliation (called by the scenarios below)
    * def rec = read('classpath:data/reconciliation.json')
    * set rec.reconciliationIdentifier = newId()
    * def signed = signer.sign('POST', '/reconciliations', rec)
    Given path 'reconciliations'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    * def id = rec.reconciliationIdentifier

  Scenario: an outcome for a started reconciliation is stored
    * def id = call read('@start')
    * def id = id.id
    * set outcome.reconciliationIdentifier = id
    * def signed = signer.sign('POST', '/reconciliation/' + id + '/response', outcome)
    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    # success status TBC in the contract
    Then match [200, 202, 204] contains responseStatus

  Scenario: an outcome for an unknown reconciliation is rejected (404)
    * def id = newId()
    * set outcome.reconciliationIdentifier = id
    * def signed = signer.sign('POST', '/reconciliation/' + id + '/response', outcome)
    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 404

  Scenario: an outcome whose body id differs from the path is rejected
    * def id = call read('@start')
    * def id = id.id
    * set outcome.reconciliationIdentifier = newId()
    * def signed = signer.sign('POST', '/reconciliation/' + id + '/response', outcome)
    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
    * checkError(response, 'reconciliationIdentifier', '')

  @idempotency
  Scenario: sending the same outcome again with the same key replays the first answer
    * def id = call read('@start')
    * def id = id.id
    * set outcome.reconciliationIdentifier = id
    * def key = uuid()
    * def signed = signer.sign('POST', '/reconciliation/' + id + '/response', outcome)
    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then match [200, 202, 204] contains responseStatus
    * def firstStatus = responseStatus
    * def firstResponse = response

    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then match responseStatus == firstStatus
    And match response == firstResponse
    And match karate.response.header('Idempotency-Replay') == 'true'

  Scenario Outline: a bad Idempotency-Key is rejected - <case>
    * def id = call read('@start')
    * def id = id.id
    * set outcome.reconciliationIdentifier = id
    * def signed = signer.sign('POST', '/reconciliation/' + id + '/response', outcome)
    * def keyHeader = <key>
    Given path 'reconciliation', id, 'response'
    And headers signed.headers
    And headers keyHeader
    And request signed.body
    When method post
    Then status 400

    Examples:
      | case          | key                                                              |
      | missing       | {}                                                               |
      | over 36 chars | ({ 'Idempotency-Key': '0123456789abcdef0123456789abcdef01234' }) |
