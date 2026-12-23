class_name Story
extends RefCounted
## Campaign text, difficulty numbers and the recipe for every round.
## The legend is a real one: the Toad King (Phaya Khankhak) made peace with Phaya Thaen, who keeps
## the rain, and rockets are how people remind him.

const DIFF := [
	{"name": "Relaxed", "heat": 0.65, "cool": 1.4, "time": 1.3, "rival": -0.10, "assist": 1.0, "trip": 0.7, "raid": 0.6, "react": 1.6,
		"about": "Bots help you steer. Good for a first evening."},
	{"name": "Festival", "heat": 1.05, "cool": 0.8, "time": 0.9, "rival": 0.0, "assist": 0.25, "trip": 1.1, "raid": 1.0, "react": 3.2,
		"about": "You steer, bots only follow. The real thing."},
	{"name": "Legend", "heat": 1.12, "cool": 0.55, "time": 0.8, "rival": 0.03, "assist": 0.0, "trip": 1.3, "raid": 1.4, "react": 5.5,
		"about": "Hot powder, more thieves, stronger rivals, less time."},
]

const WHO := {
	"granny": {"name": "Grandma Boua", "color": Color("d6478c")},
	"toad": {"name": "The Toad King", "color": Color("5f9e3a")},
	"chief": {"name": "Chief Thong", "color": Color("4a3f8f")},
}

const CHAPTERS := [
	{"title": "The Dry Season", "tier": 0, "segs": ["village", "river", "paddy"], "night": false, "storm": false, "raiders": 0,
		"about": "No rain for four months. A talking toad has a plan.",
		"intro": [
			["granny", "Four months without a cloud. Even the buffalo have started complaining."],
			["toad", "Good evening. Down here, on the jar. I'm the Toad King. Yes, the one from the story."],
			["granny", "The toad is talking. Fine. It's been that kind of year."],
			["toad", "Long ago I made a deal with Phaya Thaen, who keeps the rain. Send up a rocket, and he remembers you."],
			["granny", "Then we'll send him one. Take the small rocket to the tower. And don't shake it!"]],
		"win": ["toad", "He opened one eye, then went back to sleep. We'll need a bigger rocket."],
		"lose": ["granny", "Into the mud with you. It's good for the skin."]},
	{"title": "Bad Neighbours", "tier": 1, "segs": ["buffalo", "village", "river", "market"], "night": false, "storm": false, "raiders": 1,
		"about": "The next village wants the rain first, and they don't play fair.",
		"intro": [
			["chief", "Ha! Is that your rocket? I've eaten with bigger chopsticks."],
			["granny", "That's Chief Thong from the next village. He cheats at everything. Even fishing."],
			["chief", "Our rocket goes up first. My boys will see to that."],
			["toad", "They'll grab your rocket and pull. Shout at them! They're brave until somebody shouts."]],
		"win": ["chief", "That was luck. Lucky wind. Lucky... toad."],
		"lose": ["chief", "Lovely mud you have here. Very soft. Enjoy it."]},
	{"title": "The Night Market", "tier": 1, "segs": ["market", "grove", "mill", "river", "temple"], "night": true, "storm": false, "raiders": 1,
		"about": "The only road is through the market, after dark, past the monkeys.",
		"intro": [
			["granny", "The market blocks the road until morning. So we carry it at night, straight through."],
			["granny", "Mind the pots. Auntie Keo counts them. She has never once been wrong."],
			["toad", "And mind the monkeys in the palm grove. They throw coconuts. We don't speak, the monkeys and I."]],
		"win": ["toad", "Now he's sitting up. I can feel it in my warts."],
		"lose": ["granny", "Auntie Keo has sent a bill. It's four pages long."]},
	{"title": "The Sky Answers Back", "tier": 2, "segs": ["temple", "hill", "river", "mill", "buffalo", "paddy"], "night": false, "storm": true, "raiders": 2,
		"about": "Phaya Thaen is awake, and in a terrible mood.",
		"intro": [
			["toad", "Well. He's awake. He's also in a mood."],
			["granny", "Is that wind? I just hung the washing out."],
			["toad", "He's testing whether you mean it. When a gust comes, push into it, or it takes the rocket."],
			["toad", "The drizzle keeps the rocket cooler. It also makes the powder damp, so don't dawdle."]],
		"win": ["granny", "One drop. I felt one drop! It might have been a bird."],
		"lose": ["toad", "He laughed. I haven't heard him laugh in nine hundred years. It wasn't a nice laugh."]},
	{"title": "A Million Thanks", "tier": 3, "segs": ["market", "hill", "grove", "river", "temple", "mill", "buffalo"], "night": true, "storm": true, "raiders": 2,
		"about": "The biggest rocket anyone has ever lifted. One try to wake the sky.",
		"intro": [
			["chief", "Wait. Don't shout. Our wells are dry. Our last rocket went sideways, into my house."],
			["chief", "My boys won't listen to me any more, and they'll still try to stop you. But I'll be cheering."],
			["granny", "Hmph. Stand over there, then. And clap properly."],
			["toad", "This is the Bang Fai Lan. A million. It has only been lifted by people who trust each other."],
			["granny", "Or by idiots."],
			["toad", "Or by idiots, yes. Off you go."]],
		"win": ["toad", "Listen. Do you hear that?"],
		"lose": ["chief", "Again! Try again! I've already told everyone I was on your side!"]},
]

const ENDING := [
	["granny", "That's rain. That's actual rain."],
	["chief", "It's raining on our side of the hill too!"],
	["toad", "Of course it is. He never checks which village sent the rocket."],
	["chief", "So all these years, we could have carried one together?"],
	["granny", "All these years, you could have been less annoying."],
	["toad", "Same time next year, then. I'll be on the jar."],
]

const POOL := ["village", "market", "river", "paddy", "buffalo", "temple", "hill", "grove", "mill"]
const WEATHER := ["Clear day", "Night", "Storm", "Stormy night"]

const TIPS := {
	"start": ["", ""],
	"village": ["The Village", "Walls ahead. Turn the rocket early, it swings wide."],
	"market": ["The Market", "Broken pots heat the rocket. Weave between them."],
	"river": ["The Old Bridge", "Pale planks are rotten. Step around them."],
	"paddy": ["Rice Fields", "Stay on the banks. Mud halves your speed."],
	"buffalo": ["Buffalo Pasture", "A red ! means it is about to charge. Move sideways."],
	"temple": ["The Temple", "Line the rocket up before each gate."],
	"hill": ["Firecracker Hill", "Kids are throwing firecrackers. Keep moving."],
	"grove": ["Monkey Grove", "Coconuts land on the red circles."],
	"mill": ["The Rice Mills", "Jump the low arm. Wait for the high one to pass."],
	"train": ["Training Yard", ""],
	"launch": ["The Launch Field", "Bring it to the red square under the tower."],
}

## Turns the lobby settings into one concrete round. Host only; the result is sent to everyone.
static func make_round(room: Dictionary, sd: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var rc := {"seed": sd, "diff": clampi(room.diff, 0, 2), "chapter": -1}
	if room.mode == 0:
		var ch: Dictionary = CHAPTERS[clampi(room.chapter, 0, CHAPTERS.size() - 1)]
		rc.merge({"chapter": room.chapter, "tier": ch.tier, "segs": (ch.segs as Array).duplicate(), "night": ch.night, "storm": ch.storm, "raiders": ch.raiders, "title": ch.title}, true)
		if rc.diff == 2 and rc.tier < 3:
			rc.raiders += 1
	else:
		var t: int = clampi(room.tier, 0, 3)
		var pool := POOL.duplicate()
		var segs: Array = []
		for i in 4 + t:
			segs.append(pool.pop_at(rng.randi() % pool.size()))
		rc.merge({"tier": t, "segs": segs, "night": room.weather in [1, 3], "storm": room.weather in [2, 3], "raiders": [0, 1, 2][rc.diff] + (1 if t > 1 else 0), "title": Rocket.TIERS[t].name}, true)
	return rc

static func training() -> Dictionary:
	return {"seed": 5, "diff": 0, "chapter": -2, "tier": 0, "segs": ["train"], "night": false, "storm": false, "raiders": 1, "title": "Training"}
