extends SceneTree
## Cada som sai de verdade, e nenhum estoura. Rodar: ./abrir.sh --headless --audio-driver Dummy -s testes/sons.gd

var _escuta := AudioEffectCapture.new()


func _init() -> void:
	_rodar.call_deferred()


## O maior volume do que saiu desde a última leitura, em decibéis.
func _pico() -> float:
	var m := 0.0
	for v in _escuta.get_buffer(_escuta.get_frames_available()):
		m = maxf(m, absf(v.x))
	return linear_to_db(maxf(m, 1e-9))


func _rodar() -> void:
	_escuta.buffer_length = 1
	AudioServer.add_bus_effect(0, _escuta)
	var ruins := 0
	var e := Estado.new()
	e.pronto = true
	var s := Sons.new(e)
	root.add_child(s)
	for t: Array in Sons.TIPOS:
		for toque: String in Sons.TOQUES if t[0] in ["chamado", "pronta"] else ["sino"]:
			e.ajustes = {"janela": {"volume": 1.0, "volumes": {t[0]: 1.0}, "toque": toque}}
			_pico()
			s._ajustar()
			s.tocar(t[0])
			await create_timer(0.4).timeout
			var pico := _pico()
			s.calar(true)
			await create_timer(0.2).timeout
			_pico()
			await create_timer(0.1).timeout
			var depois := _pico()
			s.calar(false)
			var ok := pico > -30 and pico < 0 and depois < -60
			ruins += 0 if ok else 1
			print("%s %s (%s): pico %.1f dB, calado %.0f dB" % ["ok    " if ok else "FALHOU", t[0], toque, pico, depois])
			e.ajustes = {}
			s._ajustar()
	print("%d ruins" % ruins)
	quit(1 if ruins else 0)
