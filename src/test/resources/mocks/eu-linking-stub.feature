Feature: Stub of the EU linking service (requirements HTTP-04)

  # Lets local and test runs see the calls the linking service makes to the EU linking service.
  # The path, request and response below are placeholders until the EU linking API is known (HTTP-02).
  #
  # Start it on its own:      ./gradlew euLinkingStub        (port 8090)
  # Or from a feature file:   karate.start({ mock: 'classpath:mocks/eu-linking-stub.feature', port: 0 })
  #
  # GET  /__admin/requests   every call received so far
  # POST /__admin/reset      forget them

  Background:
    * def received = []

  Scenario: pathMatches('/__admin/requests') && methodIs('get')
    * def response = received

  Scenario: pathMatches('/__admin/reset') && methodIs('post')
    * def received = []
    * def responseStatus = 204

  Scenario: pathMatches('/links') && methodIs('post')
    * def entry = ({ method: requestMethod, path: requestUri, headers: requestHeaders, body: request })
    * karate.appendTo('received', entry)
    * def responseStatus = 201
    * def response = ({ linkId: java.util.UUID.randomUUID() + '', status: 'LINKED' })

  Scenario:
    * def responseStatus = 404
    * def response = ({ error: 'no stub for ' + requestMethod + ' ' + requestUri })
