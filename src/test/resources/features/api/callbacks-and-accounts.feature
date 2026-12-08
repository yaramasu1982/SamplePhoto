@api
Feature: Outcome callbacks, reconciliations and account validation
  Request bodies for these operations were not visible in the API definition reviewed, so the payloads
  below are placeholders (TBC). The header rules are the same as POST /transactions.
  Run: ./gradlew test -Dkarate.tags=@api     (without the service: add -DLINKING_SERVICE_MOCK=true)

  Background:
    * url linkingService.baseUrl
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner(linkingService.signing)
    * def uuid = function(){ return java.util.UUID.randomUUID() + '' }
    * def httpCall = read('classpath:common/http-call.js')
    * def postSigned =
      """
      function(path, payload) {
        var signed = signer.sign('POST', path, payload);
        var headers = karate.merge(signed.headers, { 'Idempotency-Key': uuid() });
        return httpCall('post', linkingService.baseUrl + path, headers, signed.body);
      }
      """

  Scenario: transaction outcome callback is accepted
    * def id = 'GB' + (100000 + Math.floor(Math.random() * 900000))
    # payload TBC from the contract
    * def result = postSigned('/transactions/' + id + '/response', { transactionIdentifier: id, outcome: 'ACCEPTED' })
    * match [200, 202, 204] contains result.status

  Scenario: a new reconciliation can be started
    # payload TBC from the contract
    * def result = postSigned('/reconciliations', { reconciliationIdentifier: uuid(), periodStart: '2026-12-01T00:00:00Z', periodEnd: '2026-12-07T23:59:59Z' })
    * match [200, 202] contains result.status

  Scenario: reconciliation outcome callback is accepted
    * def id = uuid()
    # path is singular 'reconciliation' as shown in Swagger; payload TBC
    * def result = postSigned('/reconciliation/' + id + '/response', { reconciliationIdentifier: id, outcome: 'COMPLETED' })
    * match [200, 202, 204] contains result.status

  Scenario: a known acquiring account identifier is valid
    Given path 'acquiring-accounts', linkingService.testData.acquiringAccount
    When method get
    Then status 200

  Scenario: an unknown acquiring account identifier is reported
    Given path 'acquiring-accounts', linkingService.testData.unknownAccount
    When method get
    Then status 404
