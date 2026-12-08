Feature: Stand-in for the linking API (WP1), for trying the api features without the real service

  # Behaves like the Swagger definition shown on localhost:8080, as far as it is known. Assumptions, to be
  # checked against the real service and contract:
  #   missing Idempotency-Key: 400; missing Signature / Signature-Input: 401
  #   same Idempotency-Key, same body: the first response is replayed
  #   same Idempotency-Key, different body: 422
  #   transactionType other than 'international-transfer': 400
  # Signatures are only checked for presence, not verified.

  Background:
    * def replays = {}
    * def required = ['transactionIdentifier', 'transactionExecutionDateTime', 'transactionType', 'transferringEtsCode', 'transferringAccountFullIdentifier', 'acquiringEtsCode', 'acquiringAccountFullIdentifier', 'unitBlocks']
    * def missingFields = function(body){ return karate.filter(required, function(f){ return body == null || body[f] == null }) }
    * def header = function(name){ return karate.request.header(name) }
    # runs every check shared by the signed POST operations; returns null if all pass, or [status, body]
    * def checkSigned =
      """
      function() {
        if (!header('idempotency-key')) return [400, { error: 'Idempotency-Key header is required' }];
        if (!header('signature') || !header('signature-input')) return [401, { error: 'request must be signed' }];
        return null;
      }
      """
    # replays a stored response for a repeated key, or stores the new one; returns [status, body]
    * def idempotent =
      """
      function(make) {
        var key = header('idempotency-key');
        var text = JSON.stringify(request);
        var seen = replays[key];
        if (seen) {
          if (seen.text != text) return [422, { error: 'Idempotency-Key reused with a different payload' }];
          return seen.result;
        }
        var result = make();
        replays[key] = { text: text, result: result };
        return result;
      }
      """
    * def reply = function(result){ karate.set('responseStatus', result[0]); karate.set('response', result[1]) }

  Scenario: pathMatches('/v3/api-docs') && methodIs('get')
    * def response = { openapi: '3.1.0', paths: { '/transactions': {}, '/transactions/{transactionId}/response': {}, '/reconciliations': {}, '/reconciliation/{reconciliationId}/response': {}, '/acquiring-accounts/{full-identifier}': {} } }

  Scenario: pathMatches('/transactions') && methodIs('post')
    * def failed = checkSigned()
    * def make =
      """
      function() {
        var missing = missingFields(request);
        if (missing.length > 0) return [400, { error: 'missing fields: ' + missing.join(', ') }];
        if (request.transactionType != 'international-transfer') return [400, { error: 'unknown transactionType' }];
        return [202, { transactionIdentifier: request.transactionIdentifier, status: 'ACCEPTED' }];
      }
      """
    * reply(failed ? failed : idempotent(make))
    * def responseHeaders = { Signature: ['sig1=:bW9jaw==:'], 'Signature-Input': ['sig1=("@status");keyid="mock"'] }

  Scenario: pathMatches('/transactions/{transactionId}/response') && methodIs('post')
    * def failed = checkSigned()
    * reply(failed ? failed : idempotent(function(){ return [200, { transactionIdentifier: pathParams.transactionId, received: true }] }))

  Scenario: pathMatches('/reconciliations') && methodIs('post')
    * def failed = checkSigned()
    * reply(failed ? failed : idempotent(function(){ return [202, { status: 'ACCEPTED' }] }))

  Scenario: pathMatches('/reconciliation/{reconciliationId}/response') && methodIs('post')
    * def failed = checkSigned()
    * reply(failed ? failed : idempotent(function(){ return [200, { reconciliationId: pathParams.reconciliationId, received: true }] }))

  Scenario: pathMatches('/acquiring-accounts/{id}') && methodIs('get')
    * def known = pathParams.id.indexOf('unknown') < 0
    * def responseStatus = known ? 200 : 404
    * def response = known ? { fullIdentifier: pathParams.id, valid: true } : { error: 'account not found' }

  Scenario:
    * def responseStatus = 404
    * def response = { error: 'no route for ' + requestMethod + ' ' + requestUri }
