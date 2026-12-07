Feature: EU linking service stub
  Checks the stub itself. Needs no Kafka, database or service.

  Background:
    * def stub = karate.start({ mock: 'classpath:mocks/eu-linking-stub.feature', port: 0 })
    * url 'http://localhost:' + stub.port

  Scenario: the stub answers and records each call
    Given path 'links'
    And request { messageId: 'abc-1', ukReference: 'UK-1' }
    When method post
    Then status 201
    And match response == { linkId: '#uuid', status: 'LINKED' }

    Given path '__admin/requests'
    When method get
    Then status 200
    And match response == '#[1]'
    And match response[0].body == { messageId: 'abc-1', ukReference: 'UK-1' }

    Given path '__admin/reset'
    And request {}
    When method post
    Then status 204

    Given path '__admin/requests'
    When method get
    Then match response == []

  Scenario: an unknown path gets 404
    Given path 'nothing-here'
    When method get
    Then status 404
