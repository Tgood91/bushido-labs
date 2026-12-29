// Compiles SevenVirtues with compiler-settings.json and writes:
//   build/SevenVirtues.json    ABI and bytecode
//   build/standard-input.json  the exact compiler input, for BaseScan verification
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { posix } from "node:path";

const solc = createRequire(import.meta.url)("solc");
const root = new URL("../", import.meta.url);
const read = (path) => readFileSync(new URL(path, root), "utf8");

const ENTRY = "src/SevenVirtues.sol";
const OZ = "lib/openzeppelin-contracts/contracts/"; // where the remappings point
const settings = JSON.parse(read("compiler-settings.json"));

// Collect the entry file and everything it imports, so the input is self-contained.
const sources = {};
function add(path) {
  if (sources[path]) return;
  const content = read(path.replace(OZ, "node_modules/@openzeppelin/contracts/"));
  sources[path] = { content };
  for (const [, target] of content.matchAll(/^import\s[^"]*"([^"]+)";/gm)) {
    add(
      target.startsWith(".")
        ? posix.join(posix.dirname(path), target)
        : target.replace("@openzeppelin/contracts/", OZ),
    );
  }
}
add(ENTRY);

const input = JSON.stringify({ language: "Solidity", sources, settings }, null, 2);
const output = JSON.parse(solc.compile(input));
if (output.errors?.length) {
  // Warnings fail the build too.
  console.error(output.errors.map((e) => e.formattedMessage).join("\n"));
  process.exit(1);
}

const { abi, evm } = output.contracts[ENTRY].SevenVirtues;
mkdirSync(new URL("build/", root), { recursive: true });
writeFileSync(new URL("build/standard-input.json", root), input);
writeFileSync(
  new URL("build/SevenVirtues.json", root),
  JSON.stringify(
    {
      compiler: solc.version(),
      abi,
      bytecode: `0x${evm.bytecode.object}`,
      deployedBytecode: `0x${evm.deployedBytecode.object}`,
    },
    null,
    2,
  ),
);
console.log(`solc ${solc.version()}; runtime ${evm.deployedBytecode.object.length / 2} bytes`);
