class_name PopulationModel
extends RefCounted

const Seed = preload("res://scripts/data/world_seed.gd")
static var _config: Dictionary = {}
static var _people: Dictionary = {}

static func config() -> Dictionary:
	if _config.is_empty():
		_config = Seed.read_json("res://data/population_simulation.json")
		for person: Dictionary in _config.people: _people[person.id] = person
	return _config

static func person(id: String) -> Dictionary:
	config()
	return _people.get(id, {})

static func plan(person: Dictionary, record: Dictionary, time: int, capacity: int) -> Dictionary:
	var now: int = posmod(time, 1440)
	var on_duty: bool = now >= int(person.shift_start) and now < int(person.shift_end)
	var lunch: bool = now >= int(person.lunch_start) and now < int(person.lunch_start) + 30
	var working_minutes: int = maxi(0, now - int(person.shift_start)) - clampi(now - int(person.lunch_start), 0, 30)
	var energy: int = clampi(100 - working_minutes / 5 + (15 if int(record.break_until) >= 0 and time >= int(record.break_until) and time < int(record.break_until) + 60 else 0), 20, 100)
	var state := "WORKING"
	if not on_duty: state = "COMMUTING" if now >= int(person.shift_start) - 15 and now < int(person.shift_start) or now >= int(person.shift_end) and now < int(person.shift_end) + 15 else "OFF_DUTY"
	elif lunch or time < int(record.break_until): state = "RESTING"
	elif capacity < 100: state = "WAITING_SERVICE"
	var goals: Dictionary = {"WORKING": "Complete scoped office work", "RESTING": "Recover energy at a seated break", "WAITING_SERVICE": "Wait for confirmed local service recovery", "COMMUTING": "Leave or approach the office", "OFF_DUTY": "Rest near the office courtyard"}
	return {"state": state, "goal": goals[state], "energy": energy, "social_need": clampi((time - int(record.contact_at)) / 6, 0, 100), "capacity_pct": capacity}
