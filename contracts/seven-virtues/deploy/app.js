const CHAINS = {
  "0x14a34": { name: "Base Sepolia", rpc: "https://sepolia.base.org", explorer: "https://sepolia.basescan.org" },
  "0x2105": { name: "Base", rpc: "https://mainnet.base.org", explorer: "https://basescan.org" },
};
const $ = (id) => document.getElementById(id);
const wallet = (method, params = []) => window.ethereum.request({ method, params });

function status(text, href) {
  $("status").textContent = text;
  if (href) {
    const a = document.createElement("a");
    a.href = href; a.textContent = "View on BaseScan"; a.target = "_blank"; a.rel = "noopener";
    $("status").append(" ", a);
  }
}

async function useChain(chainId) {
  const { name, rpc, explorer } = CHAINS[chainId];
  try {
    await wallet("wallet_switchEthereumChain", [{ chainId }]);
  } catch (e) {
    if ((e.data?.originalError?.code ?? e.code) !== 4902) throw e; // 4902: wallet doesn't know the chain
    await wallet("wallet_addEthereumChain", [{
      chainId, chainName: name, rpcUrls: [rpc], blockExplorerUrls: [explorer],
      nativeCurrency: { name: "Ether", symbol: "ETH", decimals: 18 },
    }]);
  }
  if (Number(await wallet("eth_chainId")) !== Number(chainId)) throw new Error(`Switch your wallet to ${name}, then try again.`);
}

async function deploy(d) {
  if (!window.ethereum) throw new Error("No wallet found. Open this page in a browser with a wallet extension, or in your wallet app's browser.");
  const chainId = $("chain").value;
  const { name, explorer } = CHAINS[chainId];
  const tokenUrl = `${explorer}/token/${d.address}`;

  status("Waiting for your wallet…");
  const [from] = await wallet("eth_requestAccounts");
  await useChain(chainId);

  const deployed = async () => (await wallet("eth_getCode", [d.address, "latest"])) !== "0x";
  if (await deployed()) return status(`SEVENV is already deployed on ${name}.`, tokenUrl);
  if ((await wallet("eth_getCode", [d.factory, "latest"])) === "0x") throw new Error(`The CREATE2 factory is missing on ${name}.`);

  const tx = { from, to: d.factory, data: d.salt + d.initCode.slice(2), value: "0x0" };
  // Dry run: the factory returns the address it would create.
  const predicted = await wallet("eth_call", [tx, "latest"]);
  if (predicted.toLowerCase() !== d.address.toLowerCase()) throw new Error("The dry run gave a different address. Nothing was sent.");

  status(`Confirm the deployment on ${name} in your wallet.`);
  const hash = await wallet("eth_sendTransaction", [tx]);
  status("Transaction sent. Waiting for confirmation…", `${explorer}/tx/${hash}`);
  for (let i = 0; i < 90; i++) {
    const receipt = await wallet("eth_getTransactionReceipt", [hash]);
    if (receipt) {
      if (receipt.status === "0x1" && (await deployed())) return status(`Deployed on ${name}.`, tokenUrl);
      return status("The transaction did not deploy the token.", `${explorer}/tx/${hash}`);
    }
    await new Promise((r) => setTimeout(r, 2000));
  }
  status("Still pending. Check the transaction before trying again.", `${explorer}/tx/${hash}`);
}

(async () => {
  $("go").disabled = true;
  try {
    const d = await (await fetch("deployment.json")).json();
    for (const key of ["recipient", "address", "factory"]) $(key).textContent = d[key];
    $("go").onclick = async () => {
      $("go").disabled = true;
      try { await deploy(d); }
      catch (e) { status(e.code === 4001 ? "Cancelled in your wallet. Nothing was sent." : e.message); }
      finally { $("go").disabled = false; }
    };
    $("go").disabled = false;
  } catch { status("Could not load the deployment details. Reload the page."); }
})();
