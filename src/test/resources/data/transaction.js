// Builds a valid transaction request, based on the example in the API definition (POST /transactions).
// Each call gives a new transactionIdentifier, so tests never collide (strategy section 7).
// Values marked TBC need confirming against the contract: ETS codes, account identifier format, and the
// unit block fields after unitSerialBlockEnd (cut off in the example).
function fn(overrides) {
  var id = 'GB' + (100000 + Math.floor(Math.random() * 900000));
  var tx = {
    transactionIdentifier: id,
    transactionExecutionDateTime: new Date().toISOString().replace(/\.\d+Z$/, 'Z'),
    transactionType: 'international-transfer',
    transferringEtsCode: 'UK',                                  // TBC
    transferringAccountFullIdentifier: 'TBC-transferring-account',
    acquiringEtsCode: 'UK',                                     // TBC: example shows UK for both
    acquiringAccountFullIdentifier: 'TBC-acquiring-account',
    unitBlocks: [
      { unitType: 'EUA', unitSerialBlockStart: 1000, unitSerialBlockEnd: 1099 }   // further fields TBC
    ]
  };
  return overrides ? karate.merge(tx, overrides) : tx;
}
