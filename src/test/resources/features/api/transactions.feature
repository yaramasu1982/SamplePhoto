@api
Feature: POST /transactions - process a new transaction (asynchronous)
  The request must be signed (HTTP Message Signatures, RFC 9421) and carry an Idempotency-Key header.
  202 means the transaction was accepted for asynchronous processing.
  Needs the linking service on linkingService.baseUrl (local: http://localhost:8080).
  Run: ./gradlew test -Dkarate.tags=@api     (without the service: add -DLINKING_SERVICE_MOCK=true)
  Strategy references: FR-02, FR-06, VAL-01, VAL-06, VAL-07.

  Background:
    * url linkingService.baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(linkingService.signing)
    * def newTransaction = read('classpath:data/transaction.js')
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    * def httpCall = read('classpath:common/http-call.js')
    # sends a signed POST /transactions; extra: headers to add or override (null removes one)
    * def submit =
      """
      function(tx, idempotencyKey, extra) {
        var signed = signer.sign('POST', '/transactions', tx);
        var headers = karate.merge(signed.headers, { 'Idempotency-Key': idempotencyKey }, extra || {});
        return httpCall('post', linkingService.baseUrl + '/transactions', headers, signed.body);
      }
      """

  Scenario: a valid signed transaction is accepted for processing
    * def tx = newTransaction()
    * def signed = signer.sign('POST', '/transactions', tx)
    Given path 'transactions'
    And headers signed.headers
    And header Idempotency-Key = uuid()
    And request signed.body
    When method post
    Then status 202
    # the service signs its response (non-repudiation from both parties)
    And match karate.response.header('Signature') == '#string'
    And match karate.response.header('Signature-Input') == '#string'

  Scenario: the same request sent again with the same Idempotency-Key gets the same answer (replay)
    * def tx = newTransaction()
    * def key = uuid()
    * def first = submit(tx, key)
    * match first.status == 202
    * def second = submit(tx, key)
    * match second.status == first.status
    * match second.body == first.body

  Scenario: reusing an Idempotency-Key with a different payload is rejected
    * def key = uuid()
    * def first = submit(newTransaction(), key)
    * match first.status == 202
    * def second = submit(newTransaction(), key)
    # 422 assumed (IETF Idempotency-Key draft); confirm the code in the contract
    * match second.status == 422

  Scenario: a request without Idempotency-Key is rejected
    * def result = submit(newTransaction(), uuid(), { 'Idempotency-Key': null })
    * match result.status == 400

  Scenario Outline: an unsigned request is rejected - missing <missing>
    * def drop = {}
    * drop['<missing>'] = null
    * def result = submit(newTransaction(), uuid(), drop)
    * match [400, 401] contains result.status

    Examples:
      | missing         |
      | Signature       |
      | Signature-Input |

  Scenario Outline: a transaction failing validation is rejected - <case>
    * def tx = newTransaction(<change>)
    * def result = submit(tx, uuid())
    * match result.status == 400

    Examples:
      | case                      | change                                   |
      | unknown transactionType   | { transactionType: 'not-a-real-type' }   |
      | missing unitBlocks        | { unitBlocks: null }                     |
      | missing transactionId     | { transactionIdentifier: null }          |
