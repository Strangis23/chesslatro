extends SceneTree

## Headless verification suite for ChessEngine and ChessAI.
## Run via:
##   flatpak run org.godotengine.Godot --headless --path /run/media/system/Games/Workbench/chesslatro --script res://tests/test_chess_rules.gd

var failures := 0
var passed := 0


func _assert_eq(actual, expected, msg: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failures += 1
		printerr("FAIL: %s | expected=%s, actual=%s" % [msg, str(expected), str(actual)])


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failures += 1
		printerr("FAIL: %s" % msg)


func _find_move_uci(engine: ChessEngine, uci: String) -> int:
	for m in engine.generate_legal_moves():
		if ChessEngine.move_to_uci(m) == uci:
			return m
	return 0


func _initialize() -> void:
	print("=== Running Standard Chess Rules & Perft Suite ===")

	_test_perft()
	_test_fools_mate_and_san()
	_test_stalemate()
	_test_castling_rules()
	_test_en_passant_and_horizontal_pin()
	_test_promotions()
	_test_insufficient_material()
	_test_threefold_repetition()
	_test_fifty_move_rule()
	_test_san_disambiguation()
	_test_undo_roundtrip()
	_test_ai_mate_in_one()

	print("=== Summary: %d passed, %d failed ===" % [passed, failures])
	quit(0 if failures == 0 else 1)


func _test_perft() -> void:
	var e := ChessEngine.new()

	# 1. Initial position
	e.reset()
	_assert_eq(e.perft(1), 20, "Start pos perft(1)")
	_assert_eq(e.perft(2), 400, "Start pos perft(2)")
	_assert_eq(e.perft(3), 8902, "Start pos perft(3)")

	# 2. Kiwipete (castling, pins, EP, captures, promotions)
	e.load_fen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1")
	_assert_eq(e.perft(1), 48, "Kiwipete perft(1)")
	_assert_eq(e.perft(2), 2039, "Kiwipete perft(2)")
	_assert_eq(e.perft(3), 97862, "Kiwipete perft(3)")

	# 3. Position 3 (EP horizontal pin)
	e.load_fen("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1")
	_assert_eq(e.perft(1), 14, "Pos3 perft(1)")
	_assert_eq(e.perft(2), 191, "Pos3 perft(2)")
	_assert_eq(e.perft(3), 2812, "Pos3 perft(3)")

	# 4. Position 4 (promotions, rook capture revoking castling)
	e.load_fen("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1")
	_assert_eq(e.perft(1), 6, "Pos4 perft(1)")
	_assert_eq(e.perft(2), 264, "Pos4 perft(2)")
	_assert_eq(e.perft(3), 9467, "Pos4 perft(3)")

	# 5. Position 5 (promotions + castling + pins)
	e.load_fen("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8")
	_assert_eq(e.perft(1), 44, "Pos5 perft(1)")
	_assert_eq(e.perft(2), 1486, "Pos5 perft(2)")
	_assert_eq(e.perft(3), 62379, "Pos5 perft(3)")
	print("Perft benchmarks checked.")


func _test_fools_mate_and_san() -> void:
	var e := ChessEngine.new()
	var ucis := ["f2f3", "e7e5", "g2g4", "d8h4"]
	var sans := []
	for u in ucis:
		var m := _find_move_uci(e, u)
		_assert_true(m != 0, "Fool's mate move exists: " + u)
		var entry := e.play_move(m)
		sans.append(entry["san"])
	_assert_eq(sans, ["f3", "e5", "g4", "Qh4#"], "Fool's mate SAN")
	_assert_eq(e.status, ChessEngine.GameStatus.CHECKMATE, "Fool's mate status")
	_assert_eq(e.winner, ChessEngine.BLACK, "Fool's mate winner")


func _test_stalemate() -> void:
	var e := ChessEngine.new()
	e.load_fen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.STALEMATE, "Stalemate detected")
	_assert_eq(e.winner, 0, "Stalemate has no winner")


func _test_castling_rules() -> void:
	var e := ChessEngine.new()
	# Both sides clear
	e.load_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_assert_true(_find_move_uci(e, "e1g1") != 0, "White O-O legal")
	_assert_true(_find_move_uci(e, "e1c1") != 0, "White O-O-O legal")

	# Execute O-O-O and verify rook moved to d1 and SAN is O-O-O
	var entry := e.play_move(_find_move_uci(e, "e1c1"))
	_assert_eq(entry["san"], "O-O-O", "Queenside castling SAN")
	_assert_eq(e.board[3], ChessEngine.WHITE | ChessEngine.ROOK, "Rook moved to d1")
	_assert_eq(e.board[0], ChessEngine.EMPTY, "a1 emptied")

	# Passing through attacked square (f1 attacked by rook on f8) -> O-O illegal
	e.load_fen("4kr2/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_assert_eq(_find_move_uci(e, "e1g1"), 0, "Cannot castle through attacked f1")
	_assert_true(_find_move_uci(e, "e1c1") != 0, "Can still castle queenside")

	# b1 attacked by rook on b8 -> Queenside castling STILL LEGAL! (King only passes d1, c1)
	e.load_fen("1r2k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_assert_true(_find_move_uci(e, "e1c1") != 0, "Queenside castling legal even if b1 is attacked")

	# In check -> castling illegal
	e.load_fen("4r2k/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_assert_eq(_find_move_uci(e, "e1g1"), 0, "Cannot castle O-O out of check")
	_assert_eq(_find_move_uci(e, "e1c1"), 0, "Cannot castle O-O-O out of check")

	# Capturing unmoved rook on h8 removes Black kingside castling right
	e.load_fen("r3k2r/8/8/8/8/8/1B6/4K3 w kq - 0 1")
	e.play_move(_find_move_uci(e, "b2h8"))
	_assert_eq(e.castling_rights & ChessEngine.CASTLE_BK, 0, "Black O-O right removed on h8 rook capture")
	_assert_true((e.castling_rights & ChessEngine.CASTLE_BQ) != 0, "Black O-O-O right preserved")


func _test_en_passant_and_horizontal_pin() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1")
	e.play_move(_find_move_uci(e, "d7d5"))
	var ep_m := _find_move_uci(e, "e5d6")
	_assert_true(ep_m != 0, "En passant available after double push")
	var entry := e.play_move(ep_m)
	_assert_eq(entry["san"], "exd6", "En passant SAN")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d5")], ChessEngine.EMPTY, "Jumped pawn removed")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("d6")], ChessEngine.WHITE | ChessEngine.PAWN, "Capturing pawn on d6")

	# Horizontal pin en passant trap: White King on a5, White Pawn on b5, Black Pawn just moved c7-c5, Black Rook on h5
	e.load_fen("7k/8/8/KPp4r/8/8/8/8 w - c6 0 1")
	_assert_eq(_find_move_uci(e, "b5c6"), 0, "Horizontally pinned en passant must be illegal")


func _test_promotions() -> void:
	var e := ChessEngine.new()
	e.load_fen("6k1/4P3/8/8/8/8/8/4K3 w - - 0 1")
	var promos := []
	for m in e.generate_legal_moves_from(ChessEngine.algebraic_to_sq("e7")):
		promos.append(ChessEngine.move_promo(m))
	_assert_eq(promos.size(), 4, "4 promotion options generated")
	# Underpromote to Knight delivering check? Put king on f6 so e8=N+ is check
	e.load_fen("8/4P3/5k2/8/8/8/8/4K3 w - - 0 1")
	var entry := e.play_move(_find_move_uci(e, "e7e8n"))
	_assert_eq(entry["san"], "e8=N+", "Underpromotion to Knight with check SAN")
	_assert_eq(e.board[ChessEngine.algebraic_to_sq("e8")], ChessEngine.WHITE | ChessEngine.KNIGHT, "Knight on e8")


func _test_insufficient_material() -> void:
	var e := ChessEngine.new()
	e.load_fen("8/8/8/4k3/8/8/8/4K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_INSUFFICIENT, "K vs K draw")

	e.load_fen("8/8/8/4k3/8/2B5/8/4K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_INSUFFICIENT, "K+B vs K draw")

	e.load_fen("8/8/8/4k3/8/2N5/8/4K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_INSUFFICIENT, "K+N vs K draw")

	# Same-colored bishops (c1 dark, f8 dark: (0+2)%2=0, (7+5)%2=0)
	e.load_fen("5b2/8/8/4k3/8/8/8/2B1K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_INSUFFICIENT, "K+B vs K+B same color draw")

	# Opposite-colored bishops (c1 dark, c8 light: (0+2)%2=0, (7+2)%2=1) -> ongoing!
	e.load_fen("2b5/8/8/4k3/8/8/8/2B1K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.ONGOING, "K+B vs K+B opposite color ongoing")

	# K+N+N vs K -> ongoing under FIDE
	e.load_fen("8/8/8/4k3/8/2NN4/8/4K3 w - - 0 1")
	_assert_eq(e.status, ChessEngine.GameStatus.ONGOING, "K+N+N vs K ongoing")


func _test_threefold_repetition() -> void:
	var e := ChessEngine.new()
	e.reset()
	# Nf3 Nf6 Ng1 Ng8 x2 => 3rd occurrence of start position
	var seq := ["g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"]
	for i in range(seq.size()):
		e.play_move(_find_move_uci(e, seq[i]))
		if i < seq.size() - 1:
			_assert_eq(e.status, ChessEngine.GameStatus.ONGOING, "Not 3-fold yet at ply %d" % i)
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_THREEFOLD, "Threefold repetition detected")

	# FIDE subtle rule: EP right available on 1st occurrence makes it distinct from subsequent occurrences
	e.load_fen("rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 2")
	# Move knights back and forth twice -> 2nd time WITHOUT ep is only 1st without-ep, 3rd total is only 2nd without-ep
	for _rep in range(2):
		e.play_move(_find_move_uci(e, "g1f3"))
		e.play_move(_find_move_uci(e, "g8f6"))
		e.play_move(_find_move_uci(e, "f3g1"))
		e.play_move(_find_move_uci(e, "f6g8"))
	_assert_eq(e.status, ChessEngine.GameStatus.ONGOING, "EP-distinct position not yet 3-fold")
	# One more cycle -> now 3rd occurrence of non-EP position!
	e.play_move(_find_move_uci(e, "g1f3"))
	e.play_move(_find_move_uci(e, "g8f6"))
	e.play_move(_find_move_uci(e, "f3g1"))
	e.play_move(_find_move_uci(e, "f6g8"))
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_THREEFOLD, "3rd occurrence without EP triggers 3-fold")


func _test_fifty_move_rule() -> void:
	var e := ChessEngine.new()
	e.load_fen("4k3/8/8/8/8/8/8/R3K3 w Q - 99 60")
	e.play_move(_find_move_uci(e, "a1a2"))
	_assert_eq(e.status, ChessEngine.GameStatus.DRAW_FIFTY_MOVE, "50-move rule draw at halfmove 100")

	# Checkmate on 100th halfmove beats 50-move rule!
	e.load_fen("6k1/5ppp/8/8/8/8/8/R5K1 w - - 99 60")
	e.play_move(_find_move_uci(e, "a1a8"))
	_assert_eq(e.status, ChessEngine.GameStatus.CHECKMATE, "Checkmate takes priority over 50-move rule")


func _test_san_disambiguation() -> void:
	var e := ChessEngine.new()
	# Two knights on b1 and f3 can both move to d2 -> Nbd2
	e.load_fen("4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1")
	var entry := e.play_move(_find_move_uci(e, "b1d2"))
	_assert_eq(entry["san"], "Nbd2", "File disambiguation SAN")

	# Two rooks on a1 and a7 can both move to a4 -> R1a4
	e.load_fen("4k3/R7/8/8/8/8/8/R3K3 w - - 0 1")
	entry = e.play_move(_find_move_uci(e, "a1a4"))
	_assert_eq(entry["san"], "R1a4", "Rank disambiguation SAN")


func _test_undo_roundtrip() -> void:
	var e := ChessEngine.new()
	e.reset()
	var start_fen := e.to_fen()
	for u in ["e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5c6", "d7c6", "e1g1"]:
		e.play_move(_find_move_uci(e, u))
	while not e.history.is_empty():
		e.undo_last_move()
	_assert_eq(e.to_fen(), start_fen, "Undo restores exact initial FEN")
	_assert_eq(e.captured_by_white.size(), 0, "Undo clears white captures")
	_assert_eq(e.captured_by_black.size(), 0, "Undo clears black captures")


func _test_ai_mate_in_one() -> void:
	var e := ChessEngine.new()
	var ai := ChessAI.new()
	e.load_fen("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1")
	var best := ai.choose_best_move(e, ChessAI.Difficulty.MEDIUM)
	_assert_eq(ChessEngine.move_to_uci(best), "a1a8", "AI finds back-rank mate in 1")

	e.reset()
	var opening_m := ai.choose_best_move(e, ChessAI.Difficulty.MEDIUM)
	_assert_true(e.generate_legal_moves().has(opening_m), "AI returns legal opening move")
