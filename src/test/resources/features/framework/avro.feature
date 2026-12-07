Feature: Avro messages
  Checks the framework itself. Needs no Kafka, database or service.

  Background:
    * def Avro = Java.type('karate.support.AvroCodec')
    * def schema = kafka.schemas.input
    * def message =
      """
      {
        "messageId": "#(java.util.UUID.randomUUID() + '')",
        "ukReference": "UK-123",
        "eventType": "CREATE",
        "occurredAt": 1765000000000,
        "comment": { "string": "created by a test" }
      }
      """

  Scenario: a message survives encoding to Avro and back
    * def bytes = Avro.encode(schema, message)
    * def decoded = Avro.decodeToMap(schema, bytes)
    * match decoded == message

  Scenario: a message that breaks the schema is refused
    * def bad = { messageId: 'x', ukReference: 'UK-1', eventType: 'NOT_A_TYPE', occurredAt: 1 }
    * def tryEncode = function(){ try { Avro.encode(schema, bad); return 'no error' } catch (e) { return e + '' } }
    * match tryEncode() contains 'does not match schema'
