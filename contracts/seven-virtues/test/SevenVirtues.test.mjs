import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";
import { createPublicClient, createWalletClient, getAddress, http, maxUint256, parseEventLogs, zeroAddress } from "viem";
import { foundry } from "viem/chains";

const { abi, bytecode, deployedBytecode } = JSON.parse(
  readFileSync(new URL("../build/SevenVirtues.json", import.meta.url)),
);
const PORT = 8599;
const SUPPLY = 7_777_111n * 10n ** 18n;
const transport = http(`http://127.0.0.1:${PORT}`);
const chain = foundry;
const pub = createPublicClient({ chain, transport, pollingInterval: 20 });

let anvil, holder, alice, bob, token, deployReceipt;

const read = (functionName, args = []) => pub.readContract({ address: token, abi, functionName, args });
const balance = (who) => read("balanceOf", [who]);
async function send(account, functionName, args) {
  // Simulating first surfaces the decoded revert reason.
  const { request } = await pub.simulateContract({ account, address: token, abi, functionName, args });
  const hash = await createWalletClient({ account, chain, transport }).writeContract(request);
  return pub.waitForTransactionReceipt({ hash });
}
async function deploy(recipient) {
  const hash = await createWalletClient({ account: alice, chain, transport }).deployContract({
    abi, bytecode, args: [recipient], gas: 3_000_000n,
  });
  return pub.waitForTransactionReceipt({ hash });
}
const revertsWith = (promise, name) =>
  assert.rejects(promise, (e) => e.walk((c) => c.data?.errorName)?.data.errorName === name);

before(async () => {
  anvil = spawn(process.execPath, ["node_modules/@foundry-rs/anvil/bin.mjs", "--port", `${PORT}`, "--hardfork", "prague", "--silent"], {
    cwd: new URL("..", import.meta.url), stdio: "inherit",
  });
  for (let i = 0; ; i++) {
    try { await pub.getChainId(); break; } catch (e) {
      if (i === 40) throw e;
      await new Promise((r) => setTimeout(r, 250));
    }
  }
  [holder, alice, bob] = await createWalletClient({ chain, transport }).getAddresses();
});
after(() => anvil?.kill());

beforeEach(async () => {
  deployReceipt = await deploy(holder);
  assert.equal(deployReceipt.status, "success");
  token = deployReceipt.contractAddress;
});

test("has the agreed name, symbol, decimals and supply", async () => {
  assert.equal(await read("name"), "Seven Virtues");
  assert.equal(await read("symbol"), "SEVENV");
  assert.equal(await read("decimals"), 18);
  assert.equal(await read("totalSupply"), SUPPLY);
});

test("mints everything to the recipient, not the deployer, in one event", async () => {
  assert.equal(await balance(holder), SUPPLY);
  assert.equal(await balance(alice), 0n);
  const logs = parseEventLogs({ abi, logs: deployReceipt.logs });
  assert.equal(logs.length, 1);
  assert.deepEqual({ ...logs[0].args }, { from: zeroAddress, to: getAddress(holder), value: SUPPLY });
});

test("cannot be deployed with the zero address as recipient", async () => {
  assert.equal((await deploy(zeroAddress)).status, "reverted");
});

test("exposes only the standard ERC-20 functions (no owner, mint, pause or fee)", () => {
  const names = abi.filter((x) => x.type === "function").map((x) => x.name).sort();
  assert.deepEqual(names, [
    "allowance", "approve", "balanceOf", "decimals", "name", "symbol", "totalSupply", "transfer", "transferFrom",
  ]);
});

test("transfers the full amount, with no fee, and keeps the supply fixed", async () => {
  await send(holder, "transfer", [alice, 777n]);
  await send(alice, "transfer", [bob, 77n]);
  assert.equal(await balance(alice), 700n);
  assert.equal(await balance(bob), 77n);
  assert.equal(await balance(holder), SUPPLY - 777n);
  assert.equal(await read("totalSupply"), SUPPLY);
});

test("a self-transfer does not change the balance", async () => {
  await send(holder, "transfer", [holder, SUPPLY]);
  assert.equal(await balance(holder), SUPPLY);
});

test("rejects overspending and transfers to the zero address", async () => {
  await revertsWith(send(alice, "transfer", [bob, 1n]), "ERC20InsufficientBalance");
  await revertsWith(send(holder, "transfer", [bob, SUPPLY + 1n]), "ERC20InsufficientBalance");
  await revertsWith(send(holder, "transfer", [zeroAddress, 1n]), "ERC20InvalidReceiver");
});

test("transferFrom spends the allowance and cannot exceed it", async () => {
  await revertsWith(send(alice, "transferFrom", [holder, bob, 1n]), "ERC20InsufficientAllowance");
  await send(holder, "approve", [alice, 100n]);
  await send(alice, "transferFrom", [holder, bob, 60n]);
  assert.equal(await read("allowance", [holder, alice]), 40n);
  assert.equal(await balance(bob), 60n);
  await revertsWith(send(alice, "transferFrom", [holder, bob, 41n]), "ERC20InsufficientAllowance");
});

test("an unlimited allowance is not used up", async () => {
  await send(holder, "approve", [alice, maxUint256]);
  await send(alice, "transferFrom", [holder, bob, 5n]);
  assert.equal(await read("allowance", [holder, alice]), maxUint256);
});

test("rejects ETH and deploys exactly the compiled bytecode", async () => {
  await assert.rejects(pub.call({ account: alice, to: token, value: 1n }));
  assert.equal(await pub.getCode({ address: token }), deployedBytecode);
  assert.ok(deployedBytecode.length / 2 - 1 <= 24_576);
});
