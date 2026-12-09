// Runs before every scenario. Loads config/<env>.json (default: local)
// and lets a few settings be changed for one run without editing files.
function fn() {
  var env = karate.env || 'local';
  var config = karate.read('classpath:config/' + env + '.json');

  // -DLINKING_SERVICE_BASE_URL=... or an environment variable of the same name
  var baseUrl = karate.properties['LINKING_SERVICE_BASE_URL'] || java.lang.System.getenv('LINKING_SERVICE_BASE_URL');
  if (baseUrl) config.baseUrl = baseUrl;

  // rfc9421 (sign requests) or none (placeholder headers, if the service does not check signatures)
  var mode = karate.properties['LINKING_SIGNING_MODE'] || java.lang.System.getenv('LINKING_SIGNING_MODE');
  if (mode) config.signing.mode = mode;

  // signing key: environment variable only, never in the repository
  var keyPath = java.lang.System.getenv('LINKING_SIGNING_KEY_PATH');
  if (keyPath) config.signing.privateKeyPath = keyPath;

  config.env = env;
  return config;
}
