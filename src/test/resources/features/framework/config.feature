Feature: Test configuration and Kafka client settings
  Checks the framework itself. Needs no Kafka, database or service.

  Background:
    * def KafkaConfig = Java.type('karate.support.KafkaConfig')

  Scenario: the chosen environment has every required setting
    * match env == '#string'
    * match kafka.bootstrapServers == '#string'
    * match kafka.topics.input == '#string'
    * match kafka.schemas.input == '#regex classpath:.+\\.avsc'
    * match db.url == '#regex jdbc:postgresql://.+'
    * match linkingService.baseUrl == '#regex https?://.+'
    * match euLinking.baseUrl == '#regex https?://.+'

  Scenario: plain local Kafka
    * def props = KafkaConfig.toMap({ bootstrapServers: 'localhost:9092' })
    * match props == { 'bootstrap.servers': 'localhost:9092', 'security.protocol': 'PLAINTEXT' }

  Scenario: SASL/SCRAM over TLS, and passwords never printed
    * def props = KafkaConfig.toMap({ bootstrapServers: 'b-1:9096', securityProtocol: 'SASL_SSL', saslMechanism: 'SCRAM-SHA-512', saslUsername: 'tester', saslPassword: 's3cret' })
    * match props['sasl.mechanism'] == 'SCRAM-SHA-512'
    * match props['sasl.jaas.config'] contains 'ScramLoginModule required username="tester"'
    * def printed = KafkaConfig.describe(props)
    * match printed !contains 's3cret'
    * match printed contains 'sasl.jaas.config=****'

  Scenario: AWS MSK with IAM authentication
    * def props = KafkaConfig.toMap({ bootstrapServers: 'b-1:9098', securityProtocol: 'SASL_SSL', saslMechanism: 'AWS_MSK_IAM' })
    * match props['sasl.jaas.config'] == 'software.amazon.msk.auth.iam.IAMLoginModule required;'
    * match props['sasl.client.callback.handler.class'] == 'software.amazon.msk.auth.iam.IAMClientCallbackHandler'

  Scenario: raw Kafka properties in kafka.extra win
    * def props = KafkaConfig.toMap({ bootstrapServers: 'x:9092', extra: { 'security.protocol': 'SSL', 'request.timeout.ms': 5000 } })
    * match props['security.protocol'] == 'SSL'
    * match props['request.timeout.ms'] == '5000'

  Scenario: SASL without a password is refused with a clear message
    * def build = function(){ try { KafkaConfig.toMap({ bootstrapServers: 'x:9096', saslMechanism: 'PLAIN', saslUsername: 'u' }); return 'no error' } catch (e) { return e + '' } }
    * match build() contains 'KAFKA_SASL_PASSWORD'
