@api
Feature: API definition is published

  Scenario: /v3/api-docs is OpenAPI 3.1 and lists the expected operations
    Given url baseUrl
    And path 'v3/api-docs'
    When method get
    Then status 200
    And match response.openapi == '#regex 3\\.1\\..*'
    And match response.paths contains { '/transactions': '#present', '/transactions/{transactionId}/response': '#present', '/reconciliations': '#present', '/reconciliation/{reconciliationId}/response': '#present', '/acquiring-accounts/{full-identifier}': '#present' }
