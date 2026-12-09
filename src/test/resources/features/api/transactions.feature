@api
Feature: POST /transactions - process a new transaction
  Every request is signed (Signature-Input, Signature, Content-Digest) and has an Idempotency-Key.
  202 = accepted for asynchronous processing.

  Background:
    * url baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    # a valid transaction with a new identifier, so tests never clash
    * def tx = read('classpath:data/transaction.json')
    * set tx.transactionIdentifier = 'GB' + (100000 + Math.floor(Math.random() * 900000))

  Scenario: a valid signed transaction is accepted
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    # the service signs its response too
    And match karate.response.header('Signature') == '#string'

  Scenario: sending the same request again with the same key returns the same answer
    * def key = uuid()
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    * def firstResponse = response

    # same key, same body: answered from the replay record, not processed again
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202
    And match response == firstResponse

  Scenario: reusing a key with a different body is rejected
    * def key = uuid()
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = key
    And request signed.body
    When method post
    Then status 202

    * set tx.transactionIdentifier = 'GB' + (100000 + Math.floor(Math.random() * 900000))
    * def changed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers changed.headers
    And header Idempotency-Key = key
    And request changed.body
    When method post
    # 422 assumed; confirm against the contract
    Then status 422

  Scenario: a request without Idempotency-Key is rejected
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And request signed.body
    When method post
    Then status 400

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
    Then assert responseStatus == 400 || responseStatus == 401

    Examples:
      | missing         |
      | Signature       |
      | Signature-Input |

  Scenario Outline: an invalid transaction is rejected - <case>
    * def tx = karate.merge(tx, <change>)
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400

    Examples:
      | case                    | change                                 |
      | unknown transactionType | { transactionType: 'not-a-real-type' } |
      | missing unitBlocks      | { unitBlocks: null }                   |
      | missing transactionId   | { transactionIdentifier: null }        |
