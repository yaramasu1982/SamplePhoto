// Starts the linking API stand-in once per run (used when linkingService.mock is true).
function fn() {
  var server = karate.start({ mock: 'classpath:mocks/linking-api-mock.feature', port: 0 });
  return { url: 'http://localhost:' + server.port };
}
