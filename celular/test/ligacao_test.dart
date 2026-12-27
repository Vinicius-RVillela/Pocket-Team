import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_team/ligacao.dart';
import 'package:pocket_team/video.dart';

void main() {
  test('o link do QR code', () {
    final f = 'a' * 64;
    final (c, codigo) =
        Computador.doLink('pocketteam://parear?h=10.0.0.2,10.0.0.3&p=47800&c=ABCD2345&f=$f')!;
    expect(c.enderecos, ['10.0.0.2', '10.0.0.3']);
    expect(c.porta, 47800);
    expect(codigo, 'ABCD2345');
    expect(Computador.doLink('https://exemplo.com'), isNull);
    expect(Computador.doLink('pocketteam://parear?h=x&p=1&c=A&f=curta'), isNull);
  });

  test('o vídeo chega cortado em qualquer lugar e só o quadro mais novo vale', () {
    List<int> numero(int n) =>
        (ByteData(4)..setUint32(0, n, Endian.little)).buffer.asUint8List();
    List<int> pacote(String nome, List<int> jpg) {
      final legenda = utf8.encode(jsonEncode({'nome': nome}));
      final p = [...numero(legenda.length), ...legenda, ...jpg];
      return [...numero(p.length), ...p];
    }

    // Um vazio (sinal de vida) e dois quadros, entregues de três em três bytes.
    final tudo = [...numero(0), ...pacote('a', [1, 2]), ...pacote('b', [3])];
    final pacotes = Pacotes();
    final vistos = <String>[];
    for (var i = 0; i < tudo.length; i += 3) {
      final q = pacotes.juntar(tudo.sublist(i, i + 3 > tudo.length ? tudo.length : i + 3));
      if (q != null) vistos.add('${q.legenda['nome']}${q.jpg}');
    }
    expect(vistos, ['a[1, 2]', 'b[3]']);
    // Chegando juntos, o primeiro ficou velho.
    expect(Pacotes().juntar(tudo)!.legenda['nome'], 'b');
  });
}
