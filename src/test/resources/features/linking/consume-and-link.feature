@service
Feature: Linking service consumes a message and calls the EU linking service
  Needs Kafka, PostgreSQL and the linking service running, with the service pointed at the EU linking
  stub (euLinking.baseUrl). Run with: ./gradlew test -Dkarate.tags=@service
  Placeholders until the service exists (TASK-03): the message schema, the stub path, and the table
  that records a processed message (requirements DB-09).

  Background:
    * def KafkaClient = Java.type('karate.support.KafkaClient')
    * def DbClient = Java.type('karate.support.DbClient')
    * def client = new KafkaClient(kafka)
    * def database = new DbClient(db)
    * def stub = euLinking.useStub ? karate.start({ mock: 'classpath:mocks/eu-linking-stub.feature', port: euLinking.stubPort }) : null
    * configure afterScenario = function(){ client.close(); if (stub) stub.stop() }
    * configure retry = { count: 30, interval: 1000 }

  Scenario: a valid message leads to one call to the EU linking service
    * def id = java.util.UUID.randomUUID() + ''
    * def message = { messageId: '#(id)', ukReference: 'UK-123', eventType: 'CREATE', occurredAt: 1765000000000, comment: null }
    * client.send({ topic: kafka.topics.input, key: id, value: message, format: kafka.messageFormat, schema: kafka.schemas.input })

    # the service called the EU linking service for this message
    * def callsFor = function(list){ return karate.filter(list, function(x){ return x.body && x.body.messageId == id }) }
    Given url euLinking.baseUrl
    And path '__admin/requests'
    And retry until callsFor(response).length > 0
    When method get
    Then match callsFor(response) == '#[1]'

    # the service recorded it (table and columns TBD, requirements DB-09)
    * def rows = database.waitForRows('select * from processed_message where message_id = ?', [id], db.pollTimeoutMs)
    * match rows == '#[1]'
