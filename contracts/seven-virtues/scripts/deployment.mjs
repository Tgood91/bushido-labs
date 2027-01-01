// Writes deploy/deployment.json for a mined CREATE2 salt:
//   npm run deployment -- 0x<32-byte salt>
import { readFileSync, writeFileSync } from "node:fs";
import { encodeDeployData, getAddress, getCreate2Address, isHex, size } from "viem";

const recipient = getAddress("0xba397faae1d5fe10c0356f2e585bef34577ab111");
const factory = "0x4e59b44847b379578588920cA78FbF26c0B4956C"; // standard CREATE2 factory
const salt = process.argv[2];
if (!isHex(salt) || size(salt) !== 32) throw new Error("Pass a 32-byte hex salt");

const root = new URL("../", import.meta.url);
const { abi, bytecode } = JSON.parse(readFileSync(new URL("build/SevenVirtues.json", root)));
const initCode = encodeDeployData({ abi, bytecode, args: [recipient] });
const address = getCreate2Address({ from: factory, salt, bytecode: initCode });
writeFileSync(
  new URL("deploy/deployment.json", root),
  `${JSON.stringify({ address, recipient, factory, salt, initCode }, null, 2)}\n`,
);
console.log(address);
