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

  // error body checks: warnings by default; -DstrictErrorChecks=true turns them into failures
  config.strictErrorChecks = (karate.properties['strictErrorChecks'] || config.strictErrorChecks + '') == 'true';

  // Checks a 400 body: { code, errors: [ { field, code } ] } (format from the service's own tests).
  // field: expected in errors[].field; text: expected anywhere in the body. Empty = not checked.
  config.checkError = function(response, field, text) {
    var body = JSON.stringify(response) || '';
    var problems = [];
    if (field) {
      var fields = [];
      var errors = response && response.errors ? response.errors : [];
      for (var i = 0; i < errors.length; i++) fields.push(errors[i].field);
      if (fields.indexOf(field) < 0) problems.push('field ' + field + ' not in errors ' + JSON.stringify(fields));
    }
    if (text && body.toLowerCase().indexOf(text.toLowerCase()) < 0) problems.push('text "' + text + '" not in response');
    if (problems.length == 0) return;
    var message = problems.join('; ') + ' | got: ' + body;
    if (config.strictErrorChecks) karate.fail(message);
    else karate.log('WARN error check:', message);
  };

  config.env = env;
  return config;
}
