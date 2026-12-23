class_name WebGhostLink
extends RefCounted
## Платформенный хелпер ссылок ?ghost=DC1-... (Web HTML5 через JavaScriptBridge,
## безопасный no-op на Desktop/Android/headless, test_url_override для автотестов).
## Контракт: docs/architecture/stage5a-ghost-duels-contract.md (§4.3).

const QUERY_PARAM: String = "ghost"

## Перекрывает URL браузера во время автотестов (например "https://example.com/game/?ghost=DC1-...").
static var test_url_override: String = ""


static func build_share_text(code: String) -> String:
	var clean_code: String = code.strip_edges()
	if clean_code.is_empty():
		return ""

	var base_url: String = _get_base_web_url()
	if base_url.begins_with("http://") or base_url.begins_with("https://"):
		return "%s?%s=%s" % [base_url, QUERY_PARAM, clean_code]
	return clean_code


static func read_initial_ghost_param() -> String:
	var override_url: String = test_url_override.strip_edges()
	if not override_url.is_empty():
		return extract_ghost_param_from_url(override_url)

	if _can_use_js_bridge():
		var href: String = str(JavaScriptBridge.eval("window.location.href", true))
		return extract_ghost_param_from_url(href)

	return ""


static func extract_ghost_param_from_url(url: String) -> String:
	var trimmed: String = url.strip_edges()
	if trimmed.is_empty():
		return ""

	# 1. Проверяем query-строку до '#' (?ghost=...).
	var hash_idx: int = trimmed.find("#")
	var before_hash: String = trimmed.substr(0, hash_idx) if hash_idx >= 0 else trimmed
	var fragment: String = trimmed.substr(hash_idx + 1) if hash_idx >= 0 else ""

	var q_idx: int = before_hash.find("?")
	if q_idx >= 0:
		var query_str: String = before_hash.substr(q_idx + 1)
		var from_query: String = _find_param_in_pairs(query_str, QUERY_PARAM)
		if not from_query.is_empty():
			return from_query

	# 2. Проверяем hash-фрагмент (#ghost=... или #route?ghost=...).
	if not fragment.is_empty():
		var frag_q: int = fragment.find("?")
		var frag_pairs: String = fragment.substr(frag_q + 1) if frag_q >= 0 else fragment
		var from_frag: String = _find_param_in_pairs(frag_pairs, QUERY_PARAM)
		if not from_frag.is_empty():
			return from_frag

	return ""


static func _get_base_web_url() -> String:
	var override_url: String = test_url_override.strip_edges()
	if not override_url.is_empty():
		return _strip_query_and_fragment(override_url)

	if _can_use_js_bridge():
		var origin_path: String = str(JavaScriptBridge.eval("window.location.origin + window.location.pathname", true))
		return _strip_query_and_fragment(origin_path)

	return ""


static func _strip_query_and_fragment(url: String) -> String:
	var result: String = url.strip_edges()
	var hash_idx: int = result.find("#")
	if hash_idx >= 0:
		result = result.substr(0, hash_idx)
	var q_idx: int = result.find("?")
	if q_idx >= 0:
		result = result.substr(0, q_idx)
	return result


static func _find_param_in_pairs(pairs_str: String, target_key: String) -> String:
	if pairs_str.is_empty():
		return ""
	var pairs: PackedStringArray = pairs_str.split("&", false)
	for pair: String in pairs:
		var eq_idx: int = pair.find("=")
		if eq_idx < 0:
			continue
		var key: String = pair.substr(0, eq_idx).strip_edges().to_lower()
		if key != target_key:
			continue
		var raw_val: String = pair.substr(eq_idx + 1).strip_edges()
		if raw_val.is_empty():
			continue
		return raw_val.uri_decode().strip_edges()
	return ""


static func _can_use_js_bridge() -> bool:
	return OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")
