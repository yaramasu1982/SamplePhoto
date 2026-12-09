@api
Feature: GET /acquiring-accounts/{full-identifier} - validate account identifier

  Background:
    * url baseUrl

  Scenario: a known account identifier is valid
    Given path 'acquiring-accounts', testData.knownAccount
    When method get
    Then status 200

  Scenario: an unknown account identifier is reported
    Given path 'acquiring-accounts', testData.unknownAccount
    When method get
    Then status 404
