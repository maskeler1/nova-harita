class_name Fmt
## Turkish number formatting: 1,42 Tn · 9,8 Mr · 310 Mn · 412 B


static func num(v: float, digits := 1) -> String:
	var neg := v < 0.0
	v = absf(v)
	var s := ""
	var scales := [[1e12, " Tn"], [1e9, " Mr"], [1e6, " Mn"], [1e3, " B"]]
	var done := false
	for sc in scales:
		if v >= sc[0]:
			var x: float = v / sc[0]
			var d := 0
			if x < 10.0:
				d = 2 if digits > 1 else 1
			elif x < 100.0:
				d = 1
			s = _dec(x, d) + sc[1]
			done = true
			break
	if not done:
		s = str(int(round(v)))
	return ("-" if neg else "") + s


static func _dec(x: float, d: int) -> String:
	if d <= 0:
		return str(int(round(x)))
	var s := String.num(x, d)
	if not s.contains("."):
		s += "." + "0".repeat(d)
	var parts := s.split(".")
	var frac: String = parts[1]
	while frac.length() > 0 and frac.ends_with("0"):
		frac = frac.substr(0, frac.length() - 1)
	if frac.is_empty():
		return parts[0]
	return parts[0] + "," + frac


## Money given in US dollars, shown in the currency of country `cur` (index).
static func money(usd: float, cur: int) -> String:
	var local := usd * Data.per_usd(cur)
	var sym: String = Data.currency_symbol(cur)
	var n := num(local, 2)
	if sym.length() <= 2:
		return sym + n
	return n + " " + sym


static func troops(n: float) -> String:
	return num(n, 1)


const MONTHS := ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]


## Game day 0 is 1 January 2027.
static func date(day: int) -> String:
	var base := Time.get_unix_time_from_datetime_dict({"year": 2027, "month": 1, "day": 1, "hour": 12})
	var d := Time.get_datetime_dict_from_unix_time(base + day * 86400)
	return "%d %s %d" % [d.day, MONTHS[int(d.month) - 1], d.year]


## Lower case with Turkish I and İ.
static func lower(s: String) -> String:
	return s.replace("I", "ı").replace("İ", "i").to_lower()


static func pct(x: float) -> String:
	return "%" + str(int(round(x * 100.0)))


# ---------------------------------------------------------------- Turkish suffixes

const _BACK := "aıou"
const _FRONT := "eiöü"
const _VOWELS := "aıoueiöü"


static func _sound(name: String) -> String:
	# what the end of the word sounds like; abbreviations (ABD, BAE) are read letter by letter
	var w := name.strip_edges()
	if w.length() >= 2 and w == w.to_upper() and w.length() <= 4:
		var last := w.substr(w.length() - 1).to_lower()
		if _VOWELS.contains(last):
			return w.to_lower()
		return w.to_lower() + "e"
	return w.to_lower()


static func _last_vowel(s: String) -> String:
	for k in range(s.length() - 1, -1, -1):
		var ch := s[k]
		if _VOWELS.contains(ch):
			return ch
	return "e"


static func _ends_vowel(s: String) -> bool:
	return s.length() > 0 and _VOWELS.contains(s[s.length() - 1])


## Ülke'ye, Gürcistan'a, ABD'ye
static func dat(name: String) -> String:
	var s := _sound(name)
	var v := _last_vowel(s)
	var e := "a" if _BACK.contains(v) else "e"
	return name + "'" + ("y" if _ends_vowel(s) else "") + e


## Gürcistan'ı, İsrail'i, Rusya'yı
static func acc(name: String) -> String:
	var s := _sound(name)
	return name + "'" + ("y" if _ends_vowel(s) else "") + _four(_last_vowel(s))


## Rusya'nın, İran'ın, ABD'nin
static func gen(name: String) -> String:
	var s := _sound(name)
	return name + "'" + ("n" if _ends_vowel(s) else "") + _four(_last_vowel(s)) + "n"


static func _four(v: String) -> String:
	match v:
		"a", "ı":
			return "ı"
		"e", "i":
			return "i"
		"o", "u":
			return "u"
		_:
			return "ü"


## Turkish capitals: "Türkiye" -> "TÜRKİYE"
static func upper(s: String) -> String:
	return s.replace("i", "İ").replace("ı", "I").to_upper()
