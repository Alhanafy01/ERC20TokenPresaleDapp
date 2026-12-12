// Compares the ABIs compiled from contracts/src with the ABIs the front end
// uses (src/abis/*.json), and the compiled function selectors with the
// selectors found in the deployed Sepolia bytecode (deployed-selectors.json).
//
// Run `forge build` in contracts/ first, then `npm run check:abi`.
// Exits with code 1 on any difference that is not listed in ALLOWED_EXTRA_ERRORS.

const fs = require('fs');
const path = require('path');
const { ethers } = require('ethers');

const root = path.resolve(__dirname, '..', '..');

const CONTRACTS = [
  { name: 'SimplePresale', published: 'src/abis/Presale.json' },
  { name: 'PlaceholderToken', published: 'src/abis/PlaceholderToken.json' }
];

// Errors that the reference contracts add on purpose: they come from
// OpenZeppelin's ReentrancyGuard and SafeERC20, which the published ABI does
// not show.
const ALLOWED_EXTRA_ERRORS = {
  SimplePresale: ['ReentrancyGuardReentrantCall()', 'SafeERC20FailedOperation(address)'],
  PlaceholderToken: []
};

const readJson = (file) => JSON.parse(fs.readFileSync(path.join(root, file), 'utf8'));

// Writes an ABI entry with sorted keys so two entries can be compared as strings.
const canonical = (value) => {
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (value && typeof value === 'object') {
    return `{${Object.keys(value)
      .sort()
      .map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`)
      .join(',')}}`;
  }
  return JSON.stringify(value);
};

// Maps "kind signature" (e.g. "function buyTokens()") to the full entry.
const entriesBySignature = (abi) => {
  const map = new Map();
  for (const entry of abi) {
    if (entry.type === 'constructor') {
      map.set('constructor', entry);
    } else if (['function', 'event', 'error'].includes(entry.type)) {
      const signature = ethers.utils.Fragment.from(entry).format('sighash');
      map.set(`${entry.type} ${signature}`, entry);
    }
  }
  return map;
};

const selector = (signature) => ethers.utils.id(signature).slice(2, 10);

let failed = false;
const fail = (message) => {
  failed = true;
  console.log(`  FAIL ${message}`);
};

const deployed = readJson('contracts/deployed-selectors.json');

for (const { name, published } of CONTRACTS) {
  const artifactPath = `contracts/out/${name}.sol/${name}.json`;
  if (!fs.existsSync(path.join(root, artifactPath))) {
    console.error(`${artifactPath} not found. Run "forge build" in contracts/ first.`);
    process.exit(1);
  }
  const compiled = entriesBySignature(readJson(artifactPath).abi);
  const expected = entriesBySignature(readJson(published).abi);

  console.log(`${name} (compiled) vs ${published}`);
  const counts = { function: 0, event: 0, error: 0, constructor: 0 };

  for (const [key, entry] of expected) {
    const kind = key.split(' ')[0];
    if (!compiled.has(key)) {
      fail(`missing in compiled ABI: ${key}`);
    } else if (canonical(compiled.get(key)) !== canonical(entry)) {
      fail(`different details (names, outputs, mutability or internalType): ${key}`);
    } else {
      counts[kind] += 1;
    }
  }
  for (const key of compiled.keys()) {
    if (expected.has(key)) continue;
    const [kind, signature] = key.split(' ');
    if (kind === 'error' && ALLOWED_EXTRA_ERRORS[name].includes(signature)) {
      console.log(`  note: extra error in compiled ABI (expected): ${signature}`);
    } else {
      fail(`not in published ABI: ${key}`);
    }
  }
  console.log(
    `  identical entries: ${counts.function} functions, ${counts.event} events, ` +
      `${counts.error} errors, ${counts.constructor} constructor`
  );

  // Function selectors against the deployed bytecode.
  const compiledSelectors = [...compiled.keys()]
    .filter((key) => key.startsWith('function '))
    .map((key) => selector(key.slice('function '.length)));
  const deployedSelectors = deployed[name].selectors;
  const notDeployed = compiledSelectors.filter((s) => !deployedSelectors.includes(s));
  const notCompiled = deployedSelectors.filter((s) => !compiledSelectors.includes(s));
  if (notDeployed.length) fail(`selectors not found in deployed bytecode: ${notDeployed.join(', ')}`);
  if (notCompiled.length) fail(`deployed selectors not in compiled ABI: ${notCompiled.join(', ')}`);
  console.log(
    `  function selectors: ${compiledSelectors.length} compiled, ${deployedSelectors.length} deployed ` +
      `(${deployed[name].address}), ${notDeployed.length + notCompiled.length} differences`
  );
}

if (failed) {
  console.log('ABI check failed.');
  process.exit(1);
}
console.log('ABI check passed.');
