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


static func pct(x: float) -> String:
	return "%" + str(int(round(x * 100.0)))
