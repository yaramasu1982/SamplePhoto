// Loads the test configuration for the environment chosen with -Dkarate.env (default: local).
// Requirements: docs/CONFIG-REQUIREMENTS.md, sections 3 to 8.
//
// 1. Non-secret values come from config/<env>.json.
// 2. Any of them can be overridden by an environment variable, or by -DNAME=value (see build.gradle).
// 3. Secrets (passwords, keys) come only from environment variables.
// 4. If a required value is missing or still "TBD", the run stops and names it.
function fn() {
  var env = karate.env || 'local';
  var config = karate.read('classpath:config/' + env + '.json');

  function setting(name, current) {
    var value = karate.properties[name] || java.lang.System.getenv(name);
    return value ? value : current;
  }
  function secret(name, current) {
    var value = java.lang.System.getenv(name);
    return value ? value : current;
  }

  var k = config.kafka;
  k.bootstrapServers = setting('KAFKA_BOOTSTRAP_SERVERS', k.bootstrapServers);
  k.securityProtocol = setting('KAFKA_SECURITY_PROTOCOL', k.securityProtocol);
  k.saslMechanism = setting('KAFKA_SASL_MECHANISM', k.saslMechanism);
  k.saslUsername = setting('KAFKA_SASL_USERNAME', k.saslUsername);
  k.saslPassword = secret('KAFKA_SASL_PASSWORD', k.saslPassword);
  k.truststorePassword = secret('KAFKA_TRUSTSTORE_PASSWORD', k.truststorePassword);
  k.keystorePassword = secret('KAFKA_KEYSTORE_PASSWORD', k.keystorePassword);
  k.topics.input = setting('KAFKA_TOPIC_INPUT', k.topics.input);
  k.topics.output = setting('KAFKA_TOPIC_OUTPUT', k.topics.output);
  k.topics.deadLetter = setting('KAFKA_TOPIC_DLQ', k.topics.deadLetter);

  var sr = config.schemaRegistry;
  sr.type = setting('SCHEMA_REGISTRY_TYPE', sr.type);
  sr.url = setting('SCHEMA_REGISTRY_URL', sr.url);
  sr.auth = secret('SCHEMA_REGISTRY_AUTH', sr.auth);

  var db = config.db;
  db.url = setting('DB_URL', db.url);
  db.username = setting('DB_USERNAME', db.username);
  db.password = secret('DB_PASSWORD', db.password);

  config.linkingService.baseUrl = setting('LINKING_SERVICE_BASE_URL', config.linkingService.baseUrl);
  var ls = config.linkingService;
  ls.mock = String(setting('LINKING_SERVICE_MOCK', ls.mock)) == 'true';
  ls.signing.mode = setting('LINKING_SIGNING_MODE', ls.signing.mode);
  ls.signing.keyId = setting('LINKING_SIGNING_KEY_ID', ls.signing.keyId);
  ls.signing.privateKeyPath = secret('LINKING_SIGNING_KEY_PATH', ls.signing.privateKeyPath);
  if (ls.mock) {
    // stand-in for the linking API, started once per run (features/api, -DLINKING_SERVICE_MOCK=true)
    ls.baseUrl = karate.callSingle('classpath:mocks/start-linking-api-mock.js').url;
  }
  config.euLinking.baseUrl = setting('EU_LINKING_BASE_URL', config.euLinking.baseUrl);
  config.euLinking.stubPort = Number(setting('EU_LINKING_STUB_PORT', config.euLinking.stubPort));
  config.euLinking.auth = secret('EU_LINKING_AUTH', config.euLinking.auth);

  // required settings: [value, name to show, where to set it]
  var required = [
    [k.bootstrapServers, 'kafka.bootstrapServers', 'KAFKA_BOOTSTRAP_SERVERS'],
    [k.topics.input, 'kafka.topics.input', 'KAFKA_TOPIC_INPUT'],
    [k.schemas.input, 'kafka.schemas.input', 'config/' + env + '.json'],
    [sr.type, 'schemaRegistry.type', 'SCHEMA_REGISTRY_TYPE'],
    [db.url, 'db.url', 'DB_URL'],
    [db.username, 'db.username', 'DB_USERNAME'],
    [db.password, 'db.password', 'DB_PASSWORD (environment variable)'],
    [config.linkingService.baseUrl, 'linkingService.baseUrl', 'LINKING_SERVICE_BASE_URL'],
    [config.euLinking.baseUrl, 'euLinking.baseUrl', 'EU_LINKING_BASE_URL']
  ];
  if (k.saslMechanism && k.saslMechanism != 'AWS_MSK_IAM') {
    required.push([k.saslUsername, 'kafka.saslUsername', 'KAFKA_SASL_USERNAME']);
    required.push([k.saslPassword, 'kafka.saslPassword', 'KAFKA_SASL_PASSWORD (environment variable)']);
  }
  var missing = [];
  for (var i = 0; i < required.length; i++) {
    var v = required[i][0];
    if (v === null || v === undefined || v === '' || v === 'TBD') {
      missing.push(required[i][1] + ' (set ' + required[i][2] + ')');
    }
  }
  if (missing.length > 0) {
    karate.fail('karate.env=' + env + ': missing settings: ' + missing.join(', '));
  }

  karate.configure('connectTimeout', config.http.connectTimeoutMs);
  karate.configure('readTimeout', config.http.readTimeoutMs);

  config.env = env;
  return config;
}
