class_name HGAIM
extends RefCounted
## HGAIMeow의 HGAIM v11 (pi-ml, 2,645만 매개변수, int8)을 Godot 안에서 돌린다. 인터넷·외부 서버 없음.
## 원래 실행기(HGAIMeow hgai11/npmodel.py)의 계산을 그대로 옮겼다: RMSNorm + RoPE + SwiGLU, 묶인 임베딩,
## KV 캐시, temperature 0.7 · top-k 40 · top-p 0.9 · 반복 벌점 1.1 · 4-gram 반복 금지 · UTF-8 바이트 제약.
##
## 빠르게: 가중치 행렬을 4×4 블록(Projection)으로 들고 `Projection * Vector4`(엔진 안 16번 곱셈)로 곱한다.
## 네이티브(PC·Android)는 행을 나눠 여러 스레드로, 웹은 한 스레드로.
## 시스템 프롬프트의 KV는 tools/export_hgaim.py가 미리 계산해 둔다(prefix_<언어>.bin). 대화는 KV를 이어 써서
## 새 질문의 토큰만 계산한다(512토큰이 차면 처음부터).

const DIR := "res://assets/hgaim/"
## 웹 빌드는 큰 .bin을 패키지에 넣지 않고, 처음 쓸 때 받아 여기에 둔다 (Brain.download_web)
const WEB_DIR := "user://hgaim/"
const BIG_FILES := ["weights.bin", "prefix_ko.bin", "prefix_en.bin", "prefix_ja.bin", "prefix_zh-Hans.bin"]


## 모델 파일 경로: 패키지에 있으면 그것, 없으면 받아 둔 곳
static func path(name: String) -> String:
	return DIR + name if FileAccess.file_exists(DIR + name) else WEB_DIR + name
const LANGS := ["ko", "en", "ja", "zh-Hans"]

var ready := false
var cfg := {}
var special := {}
var n_embd := 384
var n_head := 6
var head_dim := 64
var n_layer := 8
var block_size := 512
var vocab_size := 32000

# 가중치
var _W := {}          # 이름 → Array[Projection] (출력 4행 × 입력 4열 블록)
var _S := {}          # 이름 → PackedFloat32Array 행 배율
var _N := {}          # 정규화 가중치
var _cos := PackedFloat32Array()
var _sin := PackedFloat32Array()

# 토크나이저
var _piece_id := {}
var _pieces := PackedStringArray()
var _scores := PackedFloat32Array()
var _types := PackedByteArray()
var _min_score := 0.0
var _byte0 := 9       # <0x00>의 id

# KV 캐시: 층마다 Array[Vector4] (위치 × n_embd/4)
var _k: Array = []
var _v: Array = []
var length := 0
var lang := ""

# 생성 설정 (HGAIMeow 기본값)
var temperature := 0.7
var top_k := 40
var top_p := 0.9
var repetition_penalty := 1.1
var no_repeat_ngram := 4
var max_new_tokens := 96

var threads := true
var _rng := RandomNumberGenerator.new()
var _pending_end := false
var cancel := false


## 파일을 읽어 가중치를 만든다 (PC에서 약 1초, 휴대폰은 몇 초). 스레드에서 불러도 된다.
func load_model() -> bool:
	var m = JSON.parse_string(FileAccess.get_file_as_string(DIR + "model.json"))
	if m == null:
		return false
	cfg = m.config
	special = m.special
	n_embd = int(cfg.n_embd)
	n_head = int(cfg.n_head)
	head_dim = n_embd / n_head
	n_layer = int(cfg.n_layer)
	block_size = int(cfg.block_size)
	vocab_size = int(cfg.vocab_size)
	var bin := FileAccess.get_file_as_bytes(path("weights.bin"))
	if bin.is_empty():
		return false
	for name in m.tensors:
		var t: Dictionary = m.tensors[name]
		var off := int(t.offset)
		var shape: Array = t.shape
		if t.kind == "q4x4":
			_W[name] = _blocks(bin, off, int(shape[0]), int(shape[1]))
		else:
			var n := 1
			for d in shape:
				n *= int(d)
			var f := bin.slice(off, off + n * 4).to_float32_array()
			if name.ends_with(".s"):
				_S[name.trim_suffix(".s")] = f
			else:
				_N[name] = f
	_load_vocab()
	# RoPE 표
	var half := head_dim / 2
	_cos.resize(block_size * half)
	_sin.resize(block_size * half)
	for p in block_size:
		for i in half:
			var inv := 1.0 / pow(float(cfg.rope_base), float(i) / half)
			_cos[p * half + i] = cos(p * inv)
			_sin[p * half + i] = sin(p * inv)
	threads = not OS.has_feature("web") and OS.get_processor_count() > 1
	ready = true
	return true


static func _blocks(bin: PackedByteArray, off: int, rows: int, cols: int) -> Array[Projection]:
	var n := (rows / 4) * (cols / 4)
	var out: Array[Projection] = []
	out.resize(n)
	var k := off
	for i in n:
		out[i] = Projection(
			Vector4(bin[k] - 128, bin[k + 1] - 128, bin[k + 2] - 128, bin[k + 3] - 128),
			Vector4(bin[k + 4] - 128, bin[k + 5] - 128, bin[k + 6] - 128, bin[k + 7] - 128),
			Vector4(bin[k + 8] - 128, bin[k + 9] - 128, bin[k + 10] - 128, bin[k + 11] - 128),
			Vector4(bin[k + 12] - 128, bin[k + 13] - 128, bin[k + 14] - 128, bin[k + 15] - 128))
		k += 16
	return out


# ------------------------------------------------------------------ 토크나이저 (SentencePiece Unigram)

func _load_vocab() -> void:
	var v: Array = JSON.parse_string(FileAccess.get_file_as_string(DIR + "vocab.json"))
	_pieces.resize(v.size())
	_scores.resize(v.size())
	_types.resize(v.size())
	_min_score = 0.0
	for i in v.size():
		var p: Array = v[i]
		_pieces[i] = p[0]
		_scores[i] = p[1]
		_types[i] = int(p[2])
		if int(p[2]) == 1:
			_piece_id[p[0]] = i
			_min_score = minf(_min_score, p[1])
		elif int(p[2]) == 6 and p[0] == "<0x00>":
			_byte0 = i


## NFKC 중 자주 쓰는 것(전각 영숫자·기호, 전각 공백)과 공백 정리
static func normalize(text: String) -> String:
	var s := ""
	for ch in text:
		var c := ch.unicode_at(0)
		if c >= 0xFF01 and c <= 0xFF5E:
			s += char(c - 0xFEE0)
		elif c == 0x3000 or c == 0x09 or c == 0x0A or c == 0x0D:
			s += " "
		else:
			s += ch
	var parts := s.split(" ", false)
	return " ".join(parts)


func encode(text: String) -> PackedInt32Array:
	var t := normalize(text)
	if t == "":
		return PackedInt32Array()
	t = "▁" + t.replace(" ", "▁")
	var n := t.length()
	var best := PackedFloat32Array()
	best.resize(n + 1)
	best.fill(-1e30)
	best[0] = 0.0
	var prev := PackedInt32Array()
	prev.resize(n + 1)
	var tok := PackedInt32Array()
	tok.resize(n + 1)
	var unk_score := _min_score - 10.0
	for i in n:
		if best[i] <= -1e29:
			continue
		var found_one := false
		for L in range(1, mini(16, n - i) + 1):
			var id = _piece_id.get(t.substr(i, L), -1)
			if id < 0:
				continue
			if L == 1:
				found_one = true
			var sc: float = best[i] + _scores[id]
			if sc > best[i + L]:
				best[i + L] = sc
				prev[i + L] = i
				tok[i + L] = id
		if not found_one:
			var sc2: float = best[i] + unk_score
			if sc2 > best[i + 1]:
				best[i + 1] = sc2
				prev[i + 1] = i
				tok[i + 1] = -1
	# 뒤에서부터 따라가며 모으기
	var spans: Array = []
	var p := n
	while p > 0:
		spans.append([prev[p], p, tok[p]])
		p = prev[p]
	spans.reverse()
	var out := PackedInt32Array()
	for s in spans:
		if s[2] >= 0:
			out.append(s[2])
		else:
			for b in t.substr(s[0], s[1] - s[0]).to_utf8_buffer():
				out.append(_byte0 + b)
	return out


func is_byte(id: int) -> bool:
	return id >= _byte0 and id < _byte0 + 256


func decode(ids) -> String:
	var bytes := PackedByteArray()
	for id in ids:
		if is_byte(id):
			bytes.append(id - _byte0)
		elif id >= 0 and id < _pieces.size() and _types[id] == 1:
			bytes.append_array(_pieces[id].replace("▁", " ").to_utf8_buffer())
	var s := bytes.get_string_from_utf8()
	return s.substr(1) if s.begins_with(" ") else s


# ------------------------------------------------------------------ 계산

var _mv_P: Array[Projection]
var _mv_x: Array[Vector4]
var _mv_cols := 0
var _mv_rows := 0
var _mv_parts: Array = []
const PARTS := 8


func _mv_part(i: int) -> void:
	var ob := _mv_rows / 4
	var a := ob * i / PARTS
	var b := ob * (i + 1) / PARTS
	var P := _mv_P
	var x := _mv_x
	var ib := _mv_cols / 4
	var res := PackedVector4Array()
	res.resize(b - a)
	for o in range(a, b):
		var acc := Vector4()
		var base := o * ib
		for j in ib:
			acc += P[base + j] * x[j]
		res[o - a] = acc
	_mv_parts[i] = res


## W(이름)·x → 출력 (행 배율 곱함)
func matvec(name: String, x: PackedFloat32Array) -> PackedFloat32Array:
	var P: Array[Projection] = _W[name]
	var s: PackedFloat32Array = _S[name]
	var rows := s.size()
	var cols := x.size()
	var x4: Array[Vector4] = []
	x4.resize(cols / 4)
	for j in cols / 4:
		x4[j] = Vector4(x[j * 4], x[j * 4 + 1], x[j * 4 + 2], x[j * 4 + 3])
	_mv_P = P
	_mv_x = x4
	_mv_cols = cols
	_mv_rows = rows
	_mv_parts = []
	_mv_parts.resize(PARTS)
	if threads:
		var g := WorkerThreadPool.add_group_task(_mv_part, PARTS, -1, true)
		WorkerThreadPool.wait_for_group_task_completion(g)
	else:
		for i in PARTS:
			_mv_part(i)
	var out := PackedFloat32Array()
	out.resize(rows)
	var o := 0
	for part in _mv_parts:
		for v in part:
			out[o] = v.x * s[o]
			out[o + 1] = v.y * s[o + 1]
			out[o + 2] = v.z * s[o + 2]
			out[o + 3] = v.w * s[o + 3]
			o += 4
	return out


static func _rms(x: PackedFloat32Array, w: PackedFloat32Array) -> PackedFloat32Array:
	var ss := 0.0
	for a in x:
		ss += a * a
	var r := 1.0 / sqrt(ss / x.size() + 1e-6)
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		out[i] = x[i] * r * w[i]
	return out


func _embed(id: int) -> PackedFloat32Array:
	var P: Array[Projection] = _W["embed.weight"]
	var ib := n_embd / 4
	var base := (id / 4) * ib
	var r := id % 4
	var sc: float = _S["embed.weight"][id]
	var out := PackedFloat32Array()
	out.resize(n_embd)
	for j in ib:
		var b: Projection = P[base + j]
		out[j * 4] = b.x[r] * sc
		out[j * 4 + 1] = b.y[r] * sc
		out[j * 4 + 2] = b.z[r] * sc
		out[j * 4 + 3] = b.w[r] * sc
	return out


func _rope(x: PackedFloat32Array, off: int, pos: int) -> void:
	var half := head_dim / 2
	for h in n_head:
		var b := off + h * head_dim
		for i in half:
			var c := _cos[pos * half + i]
			var s := _sin[pos * half + i]
			var a := x[b + i]
			var bb := x[b + half + i]
			x[b + i] = a * c - bb * s
			x[b + half + i] = a * s + bb * c


## 토큰 하나를 넣고(캐시에 쌓음) 다음 토큰의 로짓을 돌려준다. want_logits=false면 로짓 계산을 건너뛴다(프롬프트).
func forward(id: int, want_logits := true) -> PackedFloat32Array:
	var pos := length
	var x := _embed(id)
	var q4n := n_embd / 4
	var hd4 := head_dim / 4
	var scale := 1.0 / sqrt(float(head_dim))
	for li in n_layer:
		var pre := "blocks.%d." % li
		var h := _rms(x, _N[pre + "n1.weight"])
		var qkv := matvec(pre + "attn.qkv.weight", h)
		_rope(qkv, 0, pos)
		_rope(qkv, n_embd, pos)
		var K: Array = _k[li]
		var V: Array = _v[li]
		for j in q4n:
			K.append(Vector4(qkv[n_embd + j * 4], qkv[n_embd + j * 4 + 1], qkv[n_embd + j * 4 + 2], qkv[n_embd + j * 4 + 3]))
			V.append(Vector4(qkv[2 * n_embd + j * 4], qkv[2 * n_embd + j * 4 + 1], qkv[2 * n_embd + j * 4 + 2], qkv[2 * n_embd + j * 4 + 3]))
		var S := pos + 1
		var y := PackedFloat32Array()
		y.resize(n_embd)
		var att := PackedFloat32Array()
		att.resize(S)
		for hh in n_head:
			var qv: Array[Vector4] = []
			for i in hd4:
				var b := hh * head_dim + i * 4
				qv.append(Vector4(qkv[b], qkv[b + 1], qkv[b + 2], qkv[b + 3]))
			var mx := -1e30
			for s in S:
				var base := s * q4n + hh * hd4
				var d := 0.0
				for i in hd4:
					d += qv[i].dot(K[base + i])
				d *= scale
				att[s] = d
				mx = maxf(mx, d)
			var sum := 0.0
			for s in S:
				var e := exp(att[s] - mx)
				att[s] = e
				sum += e
			var acc: Array[Vector4] = []
			acc.resize(hd4)
			acc.fill(Vector4())
			for s in S:
				var w := att[s] / sum
				var base := s * q4n + hh * hd4
				for i in hd4:
					acc[i] += V[base + i] * w
			for i in hd4:
				var b := hh * head_dim + i * 4
				y[b] = acc[i].x
				y[b + 1] = acc[i].y
				y[b + 2] = acc[i].z
				y[b + 3] = acc[i].w
		var pr := matvec(pre + "attn.proj.weight", y)
		for i in n_embd:
			x[i] += pr[i]
		h = _rms(x, _N[pre + "n2.weight"])
		var g := matvec(pre + "ff.gate.weight", h)
		var u := matvec(pre + "ff.up.weight", h)
		for i in g.size():
			g[i] = g[i] / (1.0 + exp(-g[i])) * u[i]
		var dn := matvec(pre + "ff.down.weight", g)
		for i in n_embd:
			x[i] += dn[i]
	length += 1
	if not want_logits:
		return PackedFloat32Array()
	return matvec("embed.weight", _rms(x, _N["norm.weight"]))


# ------------------------------------------------------------------ 대화

## 언어별 시스템 머리말의 KV를 불러와 대화를 처음부터
func reset(l: String) -> void:
	if not l in LANGS:
		l = "en"
	lang = l
	_k.clear()
	_v.clear()
	var f := FileAccess.get_file_as_bytes(path("prefix_%s.bin" % l)).to_float32_array()
	var q4n := n_embd / 4
	var T := f.size() / (n_layer * 2 * n_embd)
	for li in n_layer:
		for which in 2:
			var arr: Array = []
			arr.resize(T * q4n)
			var base := (li * 2 + which) * T * n_embd
			for j in T * q4n:
				var o := base + j * 4
				arr[j] = Vector4(f[o], f[o + 1], f[o + 2], f[o + 3])
			if which == 0:
				_k.append(arr)
			else:
				_v.append(arr)
	length = T
	_pending_end = false


## 질문 언어 (HGAIMeow langs.detect_lang을 줄인 것): 한글 → ko, 가나 → ja, 한자 → zh-Hans, 그 밖 → en
static func detect_lang(text: String, fallback := "ko") -> String:
	var hangul := 0
	var kana := 0
	var han := 0
	var latin := 0
	for ch in text:
		var c := ch.unicode_at(0)
		if c >= 0xAC00 and c <= 0xD7A3 or c >= 0x3131 and c <= 0x318E:
			hangul += 1
		elif c >= 0x3040 and c <= 0x30FF:
			kana += 1
		elif c >= 0x4E00 and c <= 0x9FFF:
			han += 1
		elif c >= 65 and c <= 90 or c >= 97 and c <= 122:
			latin += 1
	var eff := hangul + kana + han + latin / 4.0
	if eff == 0:
		return fallback
	if hangul >= maxf(1.0, 0.3 * eff):
		return "ko"
	if kana > 0 and kana >= 0.08 * (kana + han):
		return "ja"
	if han > 0:
		return "zh-Hans"
	return "en"


## 한 번 묻고 답 받기. on_delta(글 조각)는 생성되는 대로 불린다(스레드에서 부르면 그 스레드에서).
## 돌려주는 값: 답 전체. 웹(스레드 없음)에서는 토큰마다 한 프레임 쉬어 화면이 멈추지 않게 한다.
func ask(question: String, on_delta: Callable = Callable(), tree: SceneTree = null) -> String:
	cancel = false
	var l := detect_lang(question, lang if lang != "" else "ko")
	if l != lang:
		reset(l)
	var U: int = special["<|user|>"]
	var E: int = special["<|end|>"]
	var A: int = special["<|assistant|>"]
	var q := encode(question)
	if q.size() > 120:
		q = q.slice(q.size() - 120)
	var prompt := PackedInt32Array()
	if _pending_end:
		prompt.append(E)
	prompt.append(U)
	prompt.append_array(q)
	prompt.append(E)
	prompt.append(A)
	if length + prompt.size() + max_new_tokens > block_size:
		reset(l)
		prompt = prompt.slice(1) if prompt[0] == E else prompt
	var logits := PackedFloat32Array()
	for i in prompt.size():
		logits = forward(prompt[i], i == prompt.size() - 1)
		if tree != null:
			await tree.process_frame
		if cancel:
			lang = ""   # 반쯤 넣은 질문: 다음에 처음부터
			return ""
	var out := PackedInt32Array()
	var grams := {}
	var u8_need := 0
	var u8_open := 0
	var lo := 0x80
	var hi := 0xBF
	var shown := ""
	_pending_end = true
	while out.size() < max_new_tokens:
		var z := logits.duplicate()
		if out.size() < 2:
			z[E] = -INF
		# 반복 벌점 (최근 64개)
		var seen := {}
		for t in out.slice(maxi(0, out.size() - 64)):
			seen[t] = true
		for t in seen:
			z[t] = z[t] * repetition_penalty if z[t] < 0 else z[t] / repetition_penalty
		# 4-gram 반복 금지
		if out.size() >= no_repeat_ngram - 1:
			var key := str(Array(out.slice(out.size() - no_repeat_ngram + 1)))
			if grams.has(key):
				for t in grams[key]:
					z[t] = -INF
		# UTF-8: 바이트 토큰은 올바른 UTF-8만
		if u8_need == 0:
			for b in 256:
				if b >= 0x80 and b < 0xC2 or b > 0xF4:
					z[_byte0 + b] = -INF
		else:
			for t in z.size():
				if not (is_byte(t) and t - _byte0 >= lo and t - _byte0 <= hi):
					z[t] = -INF
		var nxt := _sample(z)
		if nxt < 0:
			break
		if nxt == E:
			break   # <|end|>는 다음 질문 때 캐시에 넣는다 (_pending_end)
		out.append(nxt)
		if out.size() >= no_repeat_ngram:
			var k := str(Array(out.slice(out.size() - no_repeat_ngram, out.size() - 1)))
			if not grams.has(k):
				grams[k] = []
			grams[k].append(nxt)
		if is_byte(nxt):
			var b := nxt - _byte0
			if u8_need > 0:
				u8_need -= 1
				u8_open = 0 if u8_need == 0 else u8_open + 1
				lo = 0x80
				hi = 0xBF
			elif b >= 0x80:
				u8_need = 1 if b < 0xE0 else (2 if b < 0xF0 else 3)
				u8_open = 1
				lo = 0x80
				hi = 0xBF
				if b == 0xE0:
					lo = 0xA0
				elif b == 0xED:
					hi = 0x9F
				elif b == 0xF0:
					lo = 0x90
				elif b == 0xF4:
					hi = 0x8F
		else:
			u8_need = 0
			u8_open = 0
		if out.size() >= 8 and Array(out.slice(out.size() - 8)).all(func(t): return t == nxt):
			break
		if u8_need == 0:
			var text := decode(out)
			if text.length() > shown.length() and on_delta.is_valid():
				on_delta.call(text.substr(shown.length()))
			shown = text
		if cancel or length >= block_size - 1:
			break
		logits = forward(nxt)
		if tree != null:
			await tree.process_frame
	if u8_open > 0:
		out = out.slice(0, out.size() - u8_open)
	var final := decode(out)
	if final.length() > shown.length() and on_delta.is_valid():
		on_delta.call(final.substr(shown.length()))
	return final


## 탐욕(temperature 0) 또는 temperature·top-k·top-p 표본
func _sample(z: PackedFloat32Array) -> int:
	if temperature <= 0.0:
		var bi := -1
		var bv := -INF
		for i in z.size():
			if z[i] > bv:
				bv = z[i]
				bi = i
		return bi
	# 위 top_k개 고르기
	var ids := PackedInt32Array()
	var vals := PackedFloat32Array()
	var lowest := -INF
	for i in z.size():
		var v := z[i]
		if v == -INF or (ids.size() >= top_k and v <= lowest):
			continue
		ids.append(i)
		vals.append(v)
		if ids.size() > top_k:
			var mi := 0
			for j in vals.size():
				if vals[j] < vals[mi]:
					mi = j
			ids.remove_at(mi)
			vals.remove_at(mi)
		if ids.size() >= top_k:
			lowest = INF
			for j in vals.size():
				lowest = minf(lowest, vals[j])
	if ids.is_empty():
		return -1
	# 큰 순서로
	var order := range(ids.size())
	order.sort_custom(func(a, b): return vals[a] > vals[b])
	var mx := vals[order[0]] / temperature
	var probs := PackedFloat32Array()
	var sum := 0.0
	for j in order:
		var p := exp(vals[j] / temperature - mx)
		probs.append(p)
		sum += p
	var cum := 0.0
	var kept := 0
	for j in probs.size():
		probs[j] /= sum
		if cum > top_p:
			break
		cum += probs[j]
		kept += 1
	var r := _rng.randf() * cum
	var acc := 0.0
	for j in kept:
		acc += probs[j]
		if r <= acc:
			return ids[order[j]]
	return ids[order[kept - 1]]
