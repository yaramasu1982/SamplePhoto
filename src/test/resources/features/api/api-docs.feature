@api
Feature: Linking API definition is published and lists the expected operations
  Needs the linking service on linkingService.baseUrl (local: http://localhost:8080).
  Run: ./gradlew test -Dkarate.tags=@api     (without the service: add -DLINKING_SERVICE_MOCK=true)

  Scenario: /v3/api-docs is OpenAPI 3.1 and has every operation shown in Swagger
    Given url linkingService.baseUrl
    And path 'v3/api-docs'
    When method get
    Then status 200
    And match response.openapi == '#regex 3\\.1\\..*'
    And match response.paths contains { '/transactions': '#present', '/transactions/{transactionId}/response': '#present', '/reconciliations': '#present', '/reconciliation/{reconciliationId}/response': '#present', '/acquiring-accounts/{full-identifier}': '#present' }
