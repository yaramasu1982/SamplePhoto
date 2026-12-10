@api @callback
Feature: POST /transactions/{transactionId}/response - transaction outcome callback (contract v1.7)
  The other side reports the outcome of a transaction. 202 = outcome stored.
  Rules from the contract and the service's own unit tests:
  - transactionIdentifier and transactionStatus are required; the identifier must be well formed
  - REJECTED needs at least one reasonsForRejection entry, and each entry needs a code
  - Idempotency-Key at most 36 characters
  Valid outcomes currently get 501 on dev (the service's tests expect that until the handler is built).

  Background:
    * url baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    * def id = 'EU' + (100000 + Math.floor(Math.random() * 900000))
    * def accepted = { transactionIdentifier: '#(id)', transactionStatus: 'ACCEPTED' }
    * def rejected = { transactionIdentifier: '#(id)', transactionStatus: 'REJECTED', reasonsForRejection: [{ code: 'reason', timestamp: '2026-11-27T14:00:00Z' }] }
    * def without = function(o, field){ return karate.filterKeys(o, karate.filter(karate.keysOf(o), function(k){ return k != field })) }

  Scenario Outline: a valid outcome is stored - <case>
    * def body = <body>
    * def signed = signer.sign('POST', '/transactions/' + id + '/response', body)
    Given path 'transactions', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202

    Examples:
      | case                 | body     |
      | ACCEPTED             | accepted |
      | REJECTED with reason | rejected |

  Scenario Outline: an invalid outcome is rejected - <case>
    * def body = <body>
    * def signed = signer.sign('POST', '/transactions/' + id + '/response', body)
    Given path 'transactions', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 400
    * checkError(response, '<errorField>', '')

    Examples:
      | case                         | body                                                     | errorField                 |
      | missing transactionId        | without(accepted, 'transactionIdentifier')               | transactionIdentifier      |
      | missing transactionStatus    | without(accepted, 'transactionStatus')                   | transactionStatus          |
      | malformed transactionId      | karate.merge(accepted, { transactionIdentifier: 'UK123' }) | transactionIdentifier    |
      | REJECTED without reasons     | without(rejected, 'reasonsForRejection')                 | reasonsForRejection        |
      | REJECTED with null reasons   | karate.merge(rejected, { reasonsForRejection: null })    | reasonsForRejection        |
      | REJECTED with empty reasons  | karate.merge(rejected, { reasonsForRejection: [] })      | reasonsForRejection        |
      | reason without a code        | karate.merge(rejected, { reasonsForRejection: [{}] })    | reasonsForRejection[0].code |

  Scenario: an Idempotency-Key longer than 36 characters is rejected
    * def signed = signer.sign('POST', '/transactions/' + id + '/response', accepted)
    Given path 'transactions', id, 'response'
    And headers signed.headers
    And header Idempotency-Key = '0123456789abcdef0123456789abcdef01234'
    And request signed.body
    When method post
    Then status 400
