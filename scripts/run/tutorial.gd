extends RefCounted
## Scripted tutorial. Pairs with RunData.tutorial_deck() (a stacked deck) and a
## "cautious" CambioAI at skill 1.0: every step below is guaranteed by that deal.
## Player steps allow exactly one action (and card); AI steps let the Teacher
## play until it's your turn again or the round ends.
## Verified by tests/test_tutorial.gd - rerun it after changing the deck, the
## steps or the AI.

const TEACHER := "Teacher"
const YOU := 0
const AI := 1

## card: [seat, slot] of the card to click. ai: the Teacher plays.
const STEPS := [
	{"action": "peek_initial", "card": [YOU, 0],
		"text": "Welcome to Cambio! The lowest hand wins. You may look at two of your cards, once. Click the glowing card to peek."},
	{"action": "peek_initial", "card": [YOU, 1],
		"text": "A 6. Now peek at the other glowing card. Remember both - they won't be shown again!"},
	{"ai": true,
		"text": "A 9. The Teacher is peeking at two of its own cards..."},
	{"action": "draw",
		"text": "Your turn. Click the deck to draw a card."},
	{"action": "swap", "card": [YOU, 1],
		"text": "A 2 - low is good! Click your 9 to swap the 2 in. The 9 goes on the pile."},
	{"ai": true,
		"text": "The Teacher is taking its turn..."},
	{"action": "match", "card": [YOU, 0],
		"text": "The Teacher discarded a 6 - and you have a 6! Click your 6 to slam it on the pile. Anyone can slam a matching card at any time, but a wrong guess costs a penalty card."},
	{"action": "draw",
		"text": "One card less to count! Now draw."},
	{"action": "discard",
		"text": "A 7! Discarding a 7 lets you peek at one of your own cards. Click the pile to discard it."},
	{"action": "ability_peek", "card": [YOU, 2],
		"text": "Click the glowing card to peek at it."},
	{"ai": true,
		"text": "A red King: 20 points, the worst card in the game! Remember where it is. The Teacher is taking its turn..."},
	{"action": "take_discard",
		"text": "The Teacher threw away a black King - worth -1, the best card there is! Click the pile to take it."},
	{"action": "swap", "card": [YOU, 3],
		"text": "Cards taken from the pile must be kept. Swap it for the glowing card - you never saw that one."},
	{"ai": true,
		"text": "Nice trade. The Teacher is taking its turn..."},
	{"action": "draw",
		"text": "A Jack. Jacks and Queens count 10; a discarded Jack does nothing. Draw a card."},
	{"action": "discard",
		"text": "A Queen! Discarding a Queen lets you swap one of your cards with someone else's, unseen. Discard it."},
	{"action": "ability_swap", "card": [YOU, 2],
		"text": "First pick the card you give away: your red King!"},
	{"action": "ability_swap", "card": [AI, 1],
		"text": "Now pick the glowing card of the Teacher's to take in return."},
	{"ai": true,
		"text": "The Teacher now holds your 20-point King and doesn't know it. The Teacher is taking its turn..."},
	{"action": "draw",
		"text": "The Teacher discarded a 9. Draw a card."},
	{"action": "discard",
		"text": "An 8! Discarding an 8 lets you peek at someone else's card. Discard it."},
	{"action": "ability_peek", "card": [AI, 3],
		"text": "Click the glowing card of the Teacher's to peek at it."},
	{"ai": true,
		"text": "The Teacher has a 10 there - remember it! The Teacher is taking its turn..."},
	{"action": "match", "card": [AI, 3],
		"text": "The Teacher discarded a 10, and you know where its other 10 is! Click that card to slam it."},
	{"action": "give", "card": [YOU, 2],
		"text": "Slamming someone else's card means giving them one of yours. Give the card you got with the Queen - you never saw it."},
	{"action": "cambio",
		"text": "Your hand: a 2 and a black King - just 1 point! Ring the bell to call CAMBIO. Everyone else gets one last turn, then all cards are revealed."},
	{"ai": true,
		"text": "The Teacher takes its last turn..."},
]

var step := 0


func done() -> bool:
	return step >= STEPS.size()


func current() -> Dictionary:
	return {} if done() else STEPS[step]


func is_ai_step() -> bool:
	return current().get("ai", false)


## The card id the current step wants clicked, or -1.
func target_card(game: CambioGame) -> int:
	var c: Array = current().get("card", [])
	if c.is_empty():
		return -1
	var id = game.hands[c[0]][c[1]]
	return -1 if id == null else id


## "" if the player may do this now, otherwise why not.
func reject(game: CambioGame, action: String, card_id: int) -> String:
	if done():
		return "The tutorial is over."
	if is_ai_step():
		return "Wait for the Teacher."
	if action != current().action:
		return "Not yet - follow the hint at the top."
	var want := target_card(game)
	if want != -1 and card_id != want:
		return "Not that one - click the glowing card."
	return ""


## Call after every successful player action.
func advance_player() -> void:
	if not done() and not is_ai_step():
		step += 1


## Skips past AI steps the Teacher has finished. Call whenever the game changes.
func update(game: CambioGame) -> void:
	while not done() and is_ai_step():
		var back_to_you: bool = game.phase == CambioGame.Phase.PLAY and game.current == YOU \
			and game.turn_state == CambioGame.Turn.AWAIT_DRAW
		if game.phase == CambioGame.Phase.ENDED or back_to_you:
			step += 1
		else:
			return


## What game.gd needs to show the step.
func view(game: CambioGame) -> Dictionary:
	var st := current()
	return {
		"text": st.get("text", ""),
		"action": st.get("action", ""),
		"card": target_card(game),
		"waiting": is_ai_step(),
		"step": step,
		"steps": STEPS.size(),
	}
