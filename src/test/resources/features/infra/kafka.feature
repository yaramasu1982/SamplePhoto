@infra
Feature: Kafka connection
  Needs Kafka (locally: podman compose up -d). Run with: ./gradlew test -Dkarate.tags=@infra

  Background:
    * def KafkaClient = Java.type('karate.support.KafkaClient')
    * def client = new KafkaClient(kafka)
    * configure afterScenario = function(){ client.close() }

  Scenario: an Avro message sent to the input topic can be read back
    * def id = java.util.UUID.randomUUID() + ''
    * def message = { messageId: '#(id)', ukReference: 'UK-123', eventType: 'CREATE', occurredAt: 1765000000000, comment: null }
    * def listener = client.listen(kafka.topics.input, 'avro', kafka.schemas.input)
    * def sent = client.send({ topic: kafka.topics.input, key: id, value: message, format: 'avro', schema: kafka.schemas.input, headers: { source: 'karate' } })
    * match sent.offset == '#number'
    * def record = listener.waitFor(id, kafka.consumeTimeoutMs)
    * listener.close()
    * match record.value == message
    * match record.headers.source == 'karate'
