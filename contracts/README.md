# Contracts (unaudited, Base Sepolia only)

| Contract | What it does |
|---|---|
| `VirtueAuditRegistry` | Running virtue totals per trader, written by an approved recorder. Each trade counts once, up to 1,000 points per virtue. |
| `ERC1155Faucet` | Free tokens, one claim per address per day. The owner opens each token id with a claim limit and a total supply. |
| `BushidoBased_Zora_v2` | Public log of strategy executions. Not a token. |

```bash
npm ci
npm run lint
forge test                        # FOUNDRY_PROFILE=deep runs every fuzz test 50,000 times
DEPLOYER=<addr> forge script script/DeployBushidoLabs.s.sol:DeployBushidoLabs --rpc-url https://sepolia.base.org
```

The last command only simulates. Add `--account <name> --broadcast --verify` to deploy. Optional: `OWNER` (default
`DEPLOYER`), `RECORDER` and `FAUCET_URI`. Never put a private key in env. Every faucet token starts closed; open one with
`setDrop(id, maxPerClaim, maxSupply)`.
