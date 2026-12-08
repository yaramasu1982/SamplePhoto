// Sends one request with karate.http and returns { status, body, headers }.
// headers: a map; a header whose value is null is not sent (used by negative tests to drop one).
function fn(method, url, headers, body) {
  var http = karate.http(url);
  for (var name in headers) {
    if (headers[name] !== null && headers[name] !== undefined) http.header(name, headers[name]);
  }
  var res = method == 'post' ? http.post(body) : http.get();
  return { status: res.status, body: res.bodyConverted, headers: res.headers };
}
