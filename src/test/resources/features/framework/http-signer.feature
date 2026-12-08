Feature: Request signing for the linking API (RFC 9421 signatures, RFC 9530 digest)
  Checks the framework itself. Needs no service.

  Background:
    * def HttpSigner = Java.type('karate.support.HttpSigner')
    * def signer = new HttpSigner({ mode: 'rfc9421', keyId: 'karate-test-key' })

  Scenario: Content-Digest matches the RFC 9530 example
    * match HttpSigner.contentDigest('{"hello": "world"}') == 'sha-256=:X48E9qOokqqrvdts8nOJRJN3OWDUoyWxBf7kbu9DBPE=:'

  Scenario: a signed POST has the required headers and its signature verifies
    * def signed = signer.sign('POST', '/transactions', { transactionIdentifier: 'GB123456' })
    * match signed.body == '{"transactionIdentifier":"GB123456"}'
    * match signed.headers['Content-Digest'] == HttpSigner.contentDigest(signed.body)
    * match signed.headers['Signature-Input'] == '#regex sig1=\\("@method" "@path" "content-digest"\\);created=\\d+;keyid="karate-test-key";alg="ed25519"'
    * match signed.headers['Signature'] == '#regex sig1=:[A-Za-z0-9+/=]+:'
    * match signer.verify('POST', '/transactions', signed) == true

  Scenario: a changed body or path no longer verifies
    * def signed = signer.sign('POST', '/transactions', { transactionIdentifier: 'GB123456' })
    * def tampered = { body: '{"transactionIdentifier":"GB999999"}', headers: '#(signed.headers)' }
    * match signer.verify('POST', '/transactions', tampered) == false
    * match signer.verify('POST', '/reconciliations', signed) == false

  Scenario: a GET is signed without a digest
    * def signed = signer.sign('GET', '/acquiring-accounts/X', null)
    * match signed.headers contains { 'Signature-Input': '#regex sig1=\\("@method" "@path"\\);.*' }
    * match signed.headers !contains { 'Content-Digest': '#notnull' }
    * match signer.verify('GET', '/acquiring-accounts/X', signed) == true
