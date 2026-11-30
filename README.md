# Tavern Quest Board

An on-chain quest / bounty board on **Gno.land** (Onyx testnet), built for the
**Gnome Tavern Hackathon** (DoraHacks × Gno.land).

Post a quest, lock a bounty in escrow, and let the tavern's hunters claim it.
The poster confirms completion — the escrow releases to the claimer. Cancel any
time before it is claimed; after a claim, only after the deadline.

- **Live realm:** https://onyx.testnets.gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests
- **Realm path:** `gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests`
- **Frontend:** https://shitycoin.github.io/tavern-quest-board/ (GitHub Pages; the board reads live from the Onyx RPC)
- **Demo video:** https://youtu.be/h1zjnElJzDU (2:49, 1280x800) — post → claim → complete + escrow release, all live on the Onyx testnet. Also in this repo as `demo.mp4`.
- **Chain:** Onyx testnet (`onyx-1`), testnet only — no real funds.

## How it works

| Step | Who | What happens |
|---|---|---|
| `PostQuest` | anyone | Sends a ugnot bounty with the call; the bounty is escrowed in the realm (min 1000 ugnot, single coin, deadline 1–365 days). |
| `ClaimQuest` | anyone except the poster | Claims an open quest before its deadline. |
| `CompleteQuest` | poster only | Confirms completion — the escrowed bounty is released to the claimer. |
| `CancelQuest` | poster only | Refunds the bounty — any time while open, or after the deadline if claimed. |

Only direct user calls are accepted (`cur.Previous().IsUserCall()`), so the
send envelope cannot be spoofed by an intermediate realm. Escrow is held by the
realm itself and moved with `banker.BankerTypeRealmSend`.

Quest state is stored in an `avl.Tree` (`strconv.Itoa(id) -> *Quest`). The realm
renders on gnoweb: board homepage + per-quest detail pages (`:id`).

## Try it (gnokey)

```bash
# Post a quest with a 5 GNOT bounty, 7-day deadline:
gnokey maketx call tavern --pkgpath gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests --func PostQuest \
  --args "Fix the tavern sign" --args "Repaint the sign above the door" --args 7 \
  --send 5000000ugnot --gas-fee 3000000ugnot --gas-wanted 6000000 \
  --chainid onyx-1 --remote https://rpc.onyx.testnets.gno.land:443 --broadcast

# Claim quest #1 / confirm completion / cancel:
gnokey maketx call tavern --pkgpath gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests --func ClaimQuest --args 1 \
  --gas-fee 2000000ugnot --gas-wanted 5000000 --chainid onyx-1 --remote https://rpc.onyx.testnets.gno.land:443 --broadcast
gnokey maketx call tavern --pkgpath gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests --func CompleteQuest --args 1 \
  --gas-fee 2000000ugnot --gas-wanted 5000000 --chainid onyx-1 --remote https://rpc.onyx.testnets.gno.land:443 --broadcast
```

Read state without a key:

```bash
gnokey query vm/qrender --data "gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests:" -remote https://rpc.onyx.testnets.gno.land:443
```

## Verified on-chain (30 Nov 2026)

Full escrow lifecycle executed against the live realm: quest #1 "Fix the
tavern sign" (5,000,000 ugnot) posted → claimed by a second test key → completed
by the poster → escrow released to the claimer (balance math exact to the
ugnot), escrow back to 0, quest status `done`. See `quests/quests_test.gno` for
the 10 unit tests (all passing).

## Develop

```bash
# needs gno v1.8.0 + gnokey, GNOROOT pointing at a gno repo checkout (tag v1.8.0)
export PATH="$HOME/.gno/bin:$PATH" GNOROOT="$PWD/gno-src"   # or your checkout
gno fmt ./quests && gno lint ./quests && gno test ./quests
```

The `gnowork.toml` at the repo root makes the vendored dependencies in
`vendor/gno.land/` (`p/nt/{avl,testutils,uassert,ufmt}/v0`,
`p/onbloc/diff/v0`, copied from the gno repo's `examples/`) resolve locally,
so `gno test` works offline — `gno mod download` cannot reach the mainnet RPC
from some sandboxed networks.

## Layout

```
quests/     the quest board realm + 10 unit tests
hello/      minimal stateful hello realm (toolchain smoke test, also deployed)
frontend/   static board UI — reads live state from the Onyx RPC (CORS open),
            generates gnokey commands for post/claim/complete
vendor/     local copies of the gno.land p/nt + p/onbloc packages the realm imports
gnowork.toml  workspace root so the vendored deps resolve locally
```

## Why this namespace?

Onyx enforces namespace authorization via `r/sys/names`: named namespaces need
a name registered through a DAO-whitelisted controller, and `r/sys/namereg`
does not exist on this testnet — so the realm lives under the deployer's
personal-address namespace (`gno.land/r/<address>/quests`), which anyone may
use for their own address. CLA enforcement is disabled on Onyx.
