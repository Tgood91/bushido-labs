// Creates the SEVENV/DRB Uniswap v3 pool on Base and adds 70% of the SEVENV
// supply plus the wallet's whole DRB balance, which together set the price.
const SEVENV = "0x111117771FdC8a73ecd37dCACc08d9F5f127A700"; // token0: the lower address
const DRB = "0x3ec2156D4c0A9CBdAB4a016633b7BcF6a8d68Ea2"; // token1
const OWNER = "0xBA397fAae1D5Fe10C0356f2e585bef34577ab111";
const FACTORY = "0x33128a8fC17869897dcE68Ed026d694621f6FDfD";
const MANAGER = "0x03a520b32C04BF3bEEf7BEb72E919cf822Ed34f1"; // Uniswap position manager
const SEVENV_AMOUNT = 54_439_777n * 10n ** 17n; // 5,443,977.7
const FEE = 100n; // 0.01%
const MAX_TICK = 887272n; // full range; this fee tier allows every tick
const chainId = "0x2105";
const explorer = "https://basescan.org";

const $ = (id) => document.getElementById(id);
const wallet = (method, params = []) => window.ethereum.request({ method, params });

// Every argument used here is a static 32-byte word, apart from multicall's list.
const word = (v) => BigInt.asUintN(256, BigInt(v)).toString(16).padStart(64, "0");
const encode = (selector, ...args) => selector + args.map(word).join("");
const read = async (to, data) => BigInt((await wallet("eth_call", [{ to, data }, "latest"])).slice(0, 66));
const balanceOf = (token) => read(token, encode("0x70a08231", OWNER));
const allowance = (token) => read(token, encode("0xdd62ed3e", OWNER, MANAGER));
const getPool = async () => "0x" + word(await read(FACTORY, encode("0x1698ee82", SEVENV, DRB, FEE))).slice(24);

function multicall(calls) {
  let offset = 32 * calls.length;
  let heads = "", tails = "";
  for (const call of calls) {
    const hex = call.slice(2);
    const padded = hex.padEnd(Math.ceil(hex.length / 64) * 64, "0");
    heads += word(offset);
    tails += word(hex.length / 2) + padded;
    offset += 32 + padded.length / 2;
  }
  return "0xac9650d8" + word(32) + word(calls.length) + heads + tails;
}

function sqrt(n) {
  let x = 1n << BigInt(Math.ceil(n.toString(2).length / 2));
  for (;;) {
    const y = (x + n / x) >> 1n;
    if (y >= x) return x;
    x = y;
  }
}

function createPoolData(drb) {
  const price = sqrt((drb << 192n) / SEVENV_AMOUNT); // sqrtPriceX96 of DRB per SEVENV
  const min = (amount) => (amount * 99n) / 100n;
  const deadline = Math.floor(Date.now() / 1000) + 1200;
  return multicall([
    encode("0x13ead562", SEVENV, DRB, FEE, price), // createAndInitializePoolIfNecessary
    encode("0x88316456", SEVENV, DRB, FEE, -MAX_TICK, MAX_TICK, SEVENV_AMOUNT, drb,
      min(SEVENV_AMOUNT), min(drb), OWNER, deadline), // mint; reverts below the minimums
  ]);
}

const format = (wei, digits = 2) => (Number(wei) / 1e18).toLocaleString("en-US", { maximumFractionDigits: digits });
function status(text, href) {
  $("status").textContent = text;
  if (href) {
    const a = document.createElement("a");
    a.href = href; a.textContent = "View on BaseScan"; a.target = "_blank"; a.rel = "noopener";
    $("status").append(" ", a);
  }
}

async function send(to, data, label) {
  status(`${label}: confirm in your wallet.`);
  const hash = await wallet("eth_sendTransaction", [{ from: OWNER, to, data, value: "0x0" }]);
  status(`${label}: waiting for confirmation…`, `${explorer}/tx/${hash}`);
  for (let i = 0; i < 90; i++) {
    const receipt = await wallet("eth_getTransactionReceipt", [hash]);
    if (receipt?.status === "0x1") return hash;
    if (receipt) throw new Error(`${label} failed. Only gas was spent.`);
    await new Promise((r) => setTimeout(r, 2000));
  }
  throw new Error(`${label} is still pending. Check your wallet before trying again.`);
}

async function approve(token, amount, label) {
  if ((await allowance(token)) >= amount) return;
  await send(token, encode("0x095ea7b3", MANAGER, amount), label);
  for (let i = 0; i < 15; i++) { // the wallet's node can lag behind the receipt
    if ((await allowance(token)) >= amount) return;
    await new Promise((r) => setTimeout(r, 1000));
  }
  throw new Error(`${label}: the approved amount is too low. Try again and don't lower it in your wallet.`);
}

async function connect() {
  if (!window.ethereum) throw new Error("No wallet found. Open this page in your wallet app's browser, or a browser with a wallet extension.");
  const [account] = await wallet("eth_requestAccounts");
  if (account?.toLowerCase() !== OWNER.toLowerCase()) throw new Error(`Switch your wallet to ${OWNER}, then try again.`);
  if (Number(await wallet("eth_chainId")) !== Number(chainId)) await wallet("wallet_switchEthereumChain", [{ chainId }]);
  if (Number(await wallet("eth_chainId")) !== Number(chainId)) throw new Error("Switch your wallet to Base, then try again.");
  if (BigInt(await getPool()) !== 0n) throw new Error("A 0.01% SEVENV/DRB pool already exists, so this page won't create another.");
  const drb = await balanceOf(DRB);
  if (drb < 10n ** 18n) throw new Error("There is no DRB in this wallet. Remove your old Uniswap position first.");
  if ((await balanceOf(SEVENV)) < SEVENV_AMOUNT) throw new Error("This wallet holds less than 5,443,977.7 SEVENV. Remove your old Uniswap position first.");
  return drb;
}

let shown; // the DRB amount the person has seen
async function run() {
  const drb = await connect();
  if (drb !== shown) {
    shown = drb;
    $("drb").textContent = format(drb);
    $("price").textContent = `1 DRB = ${format((SEVENV_AMOUNT * 10n ** 18n) / drb)} SEVENV (1 SEVENV = ${format((drb * 10n ** 18n) / SEVENV_AMOUNT, 6)} DRB)`;
    $("go").textContent = "Create the pool";
    return status("Check the amounts above, then create the pool.");
  }
  await approve(SEVENV, SEVENV_AMOUNT, "Step 1 of 3, approve SEVENV");
  await approve(DRB, drb, "Step 2 of 3, approve DRB");
  const data = createPoolData(drb);
  await wallet("eth_call", [{ from: OWNER, to: MANAGER, data }, "latest"]); // dry run
  const hash = await send(MANAGER, data, "Step 3 of 3, create the pool");
  $("go").hidden = true;
  status("Pool created.", `${explorer}/tx/${hash}`);
}

$("owner").textContent = OWNER;
$("go").onclick = async () => {
  $("go").disabled = true;
  try { await run(); }
  catch (e) { status(e.code === 4001 ? "Cancelled in your wallet." : e.message); }
  finally { $("go").disabled = false; }
};
