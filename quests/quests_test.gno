package quests

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"
	"time"

	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func resetTestState() {
	quests = avl.Tree{}
	counter = 0
	escrowed = 0
}

func pkgAddr() address {
	return chain.PackageAddress("gno.land/r/g1emhyuk6h4ylhjsclv2pplsckdt3548galjmfs7/quests")
}

func fundRealm() {
	testing.IssueCoins(pkgAddr(), chain.Coins{{"ugnot", 100000000}})
}

// postAs posts a quest as `poster` with the given bounty, simulating the
// send envelope. Returns the quest id.
func postAs(cur realm, t *testing.T, poster address, bounty int64, days int) int {
	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: bounty}})
	return PostQuest(cross(cur), "Fix the tavern sign", "Repaint the sign above the door", days)
}

func TestPostQuest(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")

	id := postAs(cur, t, poster, 5000000, 7)
	uassert.Equal(t, 1, id)
	uassert.Equal(t, 1, QuestCount())
	uassert.Equal(t, int64(5000000), Escrowed())

	q := mustGet(1)
	uassert.Equal(t, "Fix the tavern sign", q.title)
	uassert.Equal(t, int64(5000000), q.bounty)
	uassert.Equal(t, poster, q.poster)
	uassert.Equal(t, StatusOpen, q.status)
	uassert.True(t, strings.Contains(GetQuest(1), "open"), "quest should render as open")
	uassert.True(t, strings.Contains(Render(""), "Fix the tavern sign"), "board should list the quest")
}

func TestPostQuestValidation(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")

	// No bounty sent.
	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{})
	uassert.AbortsWithMessage(t, cur, "bounty must be a single ugnot coin of at least 1000ugnot", func() {
		PostQuest(cross(cur), "Title", "Desc", 7)
	})

	// Wrong denom.
	testing.SetOriginSend(chain.Coins{{Denom: "uatom", Amount: 5000000}})
	uassert.AbortsWithMessage(t, cur, "bounty must be a single ugnot coin of at least 1000ugnot", func() {
		PostQuest(cross(cur), "Title", "Desc", 7)
	})

	// Bounty below the minimum.
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 999}})
	uassert.AbortsWithMessage(t, cur, "bounty must be a single ugnot coin of at least 1000ugnot", func() {
		PostQuest(cross(cur), "Title", "Desc", 7)
	})

	// Empty title.
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 5000000}})
	uassert.AbortsWithMessage(t, cur, "title must be 1-100 chars", func() {
		PostQuest(cross(cur), "   ", "Desc", 7)
	})

	// Deadline out of range.
	uassert.AbortsWithMessage(t, cur, "deadline must be 1-365 days", func() {
		PostQuest(cross(cur), "Title", "Desc", 400)
	})

	uassert.Equal(t, 0, QuestCount())
	uassert.Equal(t, int64(0), Escrowed())
}

func TestClaimAndComplete(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	claimer := testutils.TestAddress("hunter1")
	rb := banker.NewReadonlyBanker()

	id := postAs(cur, t, poster, 2000000, 7)
	before := rb.GetCoin(claimer, "ugnot")

	testing.SetRealm(testing.NewUserRealm(claimer))
	testing.SetOriginSend(chain.Coins{})
	ClaimQuest(cross(cur), id)
	uassert.Equal(t, StatusClaimed, mustGet(id).status)
	uassert.Equal(t, claimer, mustGet(id).claimer)

	testing.SetRealm(testing.NewUserRealm(poster))
	CompleteQuest(cross(cur), id)
	uassert.Equal(t, StatusDone, mustGet(id).status)
	uassert.Equal(t, int64(0), Escrowed())
	uassert.Equal(t, before+2000000, rb.GetCoin(claimer, "ugnot"))
	uassert.True(t, strings.Contains(GetQuest(id), "done"), "quest should render as done")
	uassert.True(t, strings.Contains(Render(":1"), "done"), "detail render should show done")
}

func TestDoubleClaim(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	hunter1 := testutils.TestAddress("hunter1")
	hunter2 := testutils.TestAddress("hunter2")

	id := postAs(cur, t, poster, 2000000, 7)
	testing.SetRealm(testing.NewUserRealm(hunter1))
	testing.SetOriginSend(chain.Coins{})
	ClaimQuest(cross(cur), id)

	testing.SetRealm(testing.NewUserRealm(hunter2))
	uassert.AbortsWithMessage(t, cur, "quest is not open", func() {
		ClaimQuest(cross(cur), id)
	})
}

func TestClaimOwnQuest(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")

	id := postAs(cur, t, poster, 2000000, 7)
	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{})
	uassert.AbortsWithMessage(t, cur, "poster cannot claim their own quest", func() {
		ClaimQuest(cross(cur), id)
	})
}

func TestCompleteByNonPoster(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	claimer := testutils.TestAddress("hunter1")

	id := postAs(cur, t, poster, 2000000, 7)

	// Complete before any claim.
	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{})
	uassert.AbortsWithMessage(t, cur, "quest is not claimed", func() {
		CompleteQuest(cross(cur), id)
	})

	// Claim, then the claimer tries to complete it themselves.
	testing.SetRealm(testing.NewUserRealm(claimer))
	ClaimQuest(cross(cur), id)
	uassert.AbortsWithMessage(t, cur, "only the poster can confirm completion", func() {
		CompleteQuest(cross(cur), id)
	})
}

func TestCancelOpen(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	rb := banker.NewReadonlyBanker()

	id := postAs(cur, t, poster, 3000000, 7)
	before := rb.GetCoin(poster, "ugnot")

	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{})
	CancelQuest(cross(cur), id)
	uassert.Equal(t, StatusCancelled, mustGet(id).status)
	uassert.Equal(t, int64(0), Escrowed())
	uassert.Equal(t, before+3000000, rb.GetCoin(poster, "ugnot"))
}

func TestCancelClaimedBeforeDeadline(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	claimer := testutils.TestAddress("hunter1")

	id := postAs(cur, t, poster, 3000000, 7)
	testing.SetRealm(testing.NewUserRealm(claimer))
	testing.SetOriginSend(chain.Coins{})
	ClaimQuest(cross(cur), id)

	// Poster cannot cancel a claimed quest before its deadline.
	testing.SetRealm(testing.NewUserRealm(poster))
	uassert.AbortsWithMessage(t, cur, "claimed quest can only be cancelled after its deadline", func() {
		CancelQuest(cross(cur), id)
	})

	// After the deadline passes, cancellation refunds the poster.
	mustGet(id).deadline = time.Now().Add(-1 * time.Hour)
	CancelQuest(cross(cur), id)
	uassert.Equal(t, StatusCancelled, mustGet(id).status)
	uassert.Equal(t, int64(0), Escrowed())
}

func TestClaimExpired(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")
	claimer := testutils.TestAddress("hunter1")

	id := postAs(cur, t, poster, 3000000, 7)
	mustGet(id).deadline = time.Now().Add(-1 * time.Hour)

	testing.SetRealm(testing.NewUserRealm(claimer))
	testing.SetOriginSend(chain.Coins{})
	uassert.AbortsWithMessage(t, cur, "quest deadline passed", func() {
		ClaimQuest(cross(cur), id)
	})
}

func TestUnknownQuest(cur realm, t *testing.T) {
	defer resetTestState()
	fundRealm()
	poster := testutils.TestAddress("poster1")

	testing.SetRealm(testing.NewUserRealm(poster))
	testing.SetOriginSend(chain.Coins{})
	uassert.AbortsWithMessage(t, cur, "unknown quest ID", func() {
		ClaimQuest(cross(cur), 999)
	})
	uassert.Equal(t, "404", GetQuest(999))
	uassert.True(t, strings.Contains(Render(":999"), "404"), "detail render should 404")
}
