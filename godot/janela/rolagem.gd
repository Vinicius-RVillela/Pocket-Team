class_name Rolagem
extends ScrollContainer
## Rolagem que cresce com o conteúdo até uma altura máxima.

var _maximo: float


func _init(filho: Control, maximo: float) -> void:
	_maximo = maximo
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filho.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(filho)
	filho.minimum_size_changed.connect(_medir)
	filho.resized.connect(_medir)
	_medir.call_deferred()


func limitar(maximo: float) -> void:
	_maximo = maximo
	_medir()


func _medir() -> void:
	custom_minimum_size.y = minf((get_child(0) as Control).get_combined_minimum_size().y, _maximo)
