class_name AcceptanceReportJSON
extends RefCounted

# Strict lexical gate before Godot's permissive JSON parser. This report format has
# only integer numbers. Bound depth and reject duplicate decoded keys at every level.
var _text := ""
var _pos := 0

func accepts(text: String) -> bool:
	_text = text
	_pos = 0
	if not _value(0): return false
	_space()
	return _pos == _text.length()

func _space() -> void:
	while _pos < _text.length() and _text[_pos] in [" ", "\t", "\r", "\n"]: _pos += 1

func _take(character: String) -> bool:
	_space()
	if _pos >= _text.length() or _text[_pos] != character: return false
	_pos += 1
	return true

func _string() -> String:
	var start := _pos
	if not _take("\""): return ""
	while _pos < _text.length():
		var code := _text.unicode_at(_pos)
		_pos += 1
		if code == 34: return _text.substr(start, _pos - start)
		if code < 32: return ""
		if code != 92: continue
		if _pos >= _text.length(): return ""
		var escape := _text[_pos]
		_pos += 1
		if escape in ["\"", "\\", "/", "b", "f", "n", "r", "t"]: continue
		if escape != "u" or _pos + 4 > _text.length(): return ""
		for digit: String in _text.substr(_pos, 4):
			if not digit in "0123456789abcdefABCDEF": return ""
		_pos += 4
	return ""

func _value(depth: int) -> bool:
	if depth > 8: return false
	_space()
	if _pos >= _text.length(): return false
	var character := _text[_pos]
	if character == "\"": return not _string().is_empty()
	if character == "{":
		_pos += 1
		if _take("}"): return true
		var keys: Dictionary = {}
		while true:
			_space()
			var token := _string()
			if token.is_empty(): return false
			var key: Variant = JSON.parse_string(token)
			if not key is String or keys.has(key): return false
			keys[key] = true
			if not _take(":") or not _value(depth + 1): return false
			if _take("}"): return true
			if not _take(","): return false
	elif character == "[":
		_pos += 1
		if _take("]"): return true
		while true:
			if not _value(depth + 1): return false
			if _take("]"): return true
			if not _take(","): return false
	else:
		for literal: String in ["true", "false", "null"]:
			if _text.substr(_pos, literal.length()) == literal:
				_pos += literal.length()
				return true
		var start := _pos
		if character == "-": _pos += 1
		if _pos >= _text.length() or not _text[_pos] in "0123456789": return false
		if _text[_pos] == "0":
			_pos += 1
		else:
			while _pos < _text.length() and _text[_pos] in "0123456789": _pos += 1
		# Bound counters before JSON converts numbers to floats or normalization
		# converts them back to ints; huge integers must never wrap into validity.
		if _pos - start > 11: return false
		var number := _text.substr(start, _pos - start).to_int()
		return number >= 0 and number <= 2147483647
	return false
