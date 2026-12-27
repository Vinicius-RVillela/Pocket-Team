/// O vídeo que chega do computador, sem tela: separar os pacotes e saber o que há em cada um.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Um quadro: a legenda (sala, agentes, avisos) e a imagem em JPEG, vazia quando só há aviso.
class Quadro {
  Quadro(this.legenda, this.jpg);
  final Map<String, dynamic> legenda;
  final Uint8List jpg;
}

const _maximo = 2 * 1024 * 1024;

int _inteiro(List<int> b, int i) =>
    b[i] | b[i + 1] << 8 | b[i + 2] << 16 | b[i + 3] << 24;

/// Os pedaços chegam cortados em qualquer lugar: junta até ter pacotes inteiros.
class Pacotes {
  final _resto = BytesBuilder(copy: false);

  /// O último quadro inteiro do que já chegou. Os anteriores ficaram velhos e são pulados.
  Quadro? juntar(List<int> pedaco) {
    _resto.add(pedaco);
    final tudo = _resto.takeBytes();
    Quadro? ultimo;
    var i = 0;
    while (tudo.length - i >= 4) {
      final n = _inteiro(tudo, i);
      if (n > _maximo) throw const FormatException('pacote grande demais');
      if (tudo.length - i - 4 < n) break;
      // Pacote vazio é só o computador dizendo que continua ligado.
      if (n > 4) ultimo = _abrir(Uint8List.sublistView(tudo, i + 4, i + 4 + n)) ?? ultimo;
      i += 4 + n;
    }
    if (i < tudo.length) _resto.add(Uint8List.fromList(Uint8List.sublistView(tudo, i)));
    return ultimo;
  }

  Quadro? _abrir(Uint8List p) {
    final n = _inteiro(p, 0);
    if (n > p.length - 4) return null;
    final legenda = jsonDecode(utf8.decode(Uint8List.sublistView(p, 4, 4 + n)));
    if (legenda is! Map<String, dynamic>) return null;
    return Quadro(legenda, Uint8List.fromList(Uint8List.sublistView(p, 4 + n)));
  }
}
