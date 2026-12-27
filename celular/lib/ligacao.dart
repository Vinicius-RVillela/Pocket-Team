/// A ligação com o computador: HTTPS com o certificado conferido pela impressão digital,
/// porque ele é feito pelo próprio programa e nenhuma autoridade o assina.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class Falha implements Exception {
  Falha(this.texto, [this.codigo = 0]);
  final String texto;
  final int codigo;
  @override
  String toString() => texto;
}

/// O vídeo aberto: os pedaços que chegam e como cortar a ligação.
class HttpVideo {
  HttpVideo(this.pedacos, this.fechar);
  final Stream<List<int>> pedacos;
  final void Function() fechar;
}

class Computador {
  Computador(
      {required this.enderecos,
      required this.porta,
      required this.digital,
      this.chave = ''});

  final List<String> enderecos;
  final int porta;
  String digital;
  String chave;

  /// O endereço que respondeu por último vai primeiro.
  int _qual = 0;

  Map<String, dynamic> paraGuardar() =>
      {'h': enderecos, 'p': porta, 'f': digital, 'k': chave};

  static Computador? doGuardado(String? texto) {
    if (texto == null) return null;
    try {
      final m = jsonDecode(texto) as Map<String, dynamic>;
      return Computador(
          enderecos: (m['h'] as List).cast<String>(),
          porta: m['p'] as int,
          digital: m['f'] as String,
          chave: m['k'] as String);
    } on Object {
      return null;
    }
  }

  /// `pocketteam://parear?h=ip,ip&p=porta&c=código&f=digital`, o que o QR code traz.
  static (Computador, String)? doLink(String link) {
    final u = Uri.tryParse(link);
    if (u == null || u.scheme != 'pocketteam' || u.host != 'parear') return null;
    final q = u.queryParameters;
    final hosts = (q['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    final porta = int.tryParse(q['p'] ?? '');
    final digital = q['f'] ?? '';
    final codigo = q['c'] ?? '';
    if (hosts.isEmpty || porta == null || digital.length != 64 || codigo.isEmpty) {
      return null;
    }
    return (Computador(enderecos: hosts, porta: porta, digital: digital), codigo);
  }

  HttpClient _cliente(void Function(String digital)? viu) {
    // Sem nenhuma autoridade conhecida, todo certificado passa por aqui.
    final c = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 5);
    c.badCertificateCallback = (cert, host, porta) {
      final visto = sha256.convert(cert.der).toString();
      viu?.call(visto);
      return visto == digital;
    };
    return c;
  }

  /// A impressão digital de quem atende no endereço, para a pessoa conferir ao digitar.
  Future<String> espiar() async {
    var visto = '';
    for (final h in enderecos) {
      final c = _cliente((d) => visto = d);
      try {
        final r = await c.getUrl(Uri.parse('https://$h:$porta/v1/saude'));
        await r.close();
      } on Object {
        // Recusar o certificado é o esperado: só queríamos vê-lo.
      } finally {
        c.close(force: true);
      }
      if (visto.isNotEmpty) return visto;
    }
    throw Falha('Não achei o computador. Confira o endereço e se os dois estão na mesma rede.');
  }

  /// O vídeo da mini câmera é um pedido que não acaba: quem chama é que o fecha.
  Future<HttpVideo> assistir() async {
    Object? erro;
    for (var i = 0; i < enderecos.length; i++) {
      final n = (_qual + i) % enderecos.length;
      final c = _cliente(null);
      try {
        final r = await c.getUrl(Uri.parse('https://${enderecos[n]}:$porta/c/camera'));
        r.headers.set('authorization', 'Bearer $chave');
        final s = await r.close().timeout(const Duration(seconds: 10));
        if (s.statusCode != 200) {
          c.close(force: true);
          throw Falha(
              s.statusCode == 401
                  ? 'Este celular não está pareado. Pareie de novo.'
                  : s.statusCode == 429
                      ? 'Já há celulares demais assistindo.'
                      : 'Atualize o Pocket Team do computador para usar a câmera.',
              s.statusCode);
        }
        _qual = n;
        return HttpVideo(s, () => c.close(force: true));
      } on Falha {
        rethrow;
      } on Object catch (e) {
        c.close(force: true);
        erro = e;
      }
    }
    throw Falha(erro is HandshakeException
        ? 'O computador não é o que foi pareado. Pareie de novo.'
        : 'Sem resposta do computador. O Pocket Team está aberto e na mesma rede?');
  }

  Future<dynamic> pedir(String metodo, String caminho,
      {Object? corpo, List<int>? bytes}) async {
    Object? erro;
    for (var i = 0; i < enderecos.length; i++) {
      final n = (_qual + i) % enderecos.length;
      final c = _cliente(null);
      var ligou = false;
      try {
        final r = await c.openUrl(
            metodo, Uri.parse('https://${enderecos[n]}:$porta$caminho'));
        ligou = true;
        _qual = n;
        if (chave.isNotEmpty) r.headers.set('authorization', 'Bearer $chave');
        if (bytes != null) {
          r.headers.contentType = ContentType.binary;
          r.contentLength = bytes.length;
          r.add(bytes);
        } else if (corpo != null) {
          final dados = utf8.encode(jsonEncode(corpo));
          r.headers.contentType = ContentType.json;
          r.contentLength = dados.length;
          r.add(dados);
        }
        final s = await r.close().timeout(const Duration(seconds: 90));
        final texto = await s.transform(utf8.decoder).join();
        dynamic dados;
        try {
          dados = texto.isEmpty ? null : jsonDecode(texto);
        } on FormatException {
          dados = null;
        }
        if (s.statusCode >= 300) {
          final m = dados is Map ? dados['erro'] : null;
          throw Falha(
              (m is Map ? m['mensagem'] as String? : null) ??
                  'O computador recusou o pedido.',
              s.statusCode);
        }
        return dados;
      } on Falha {
        rethrow;
      } on Object catch (e) {
        erro = e;
        // Já tinha ligado: repetir noutro endereço poderia mandar o pedido duas vezes.
        if (ligou) break;
      } finally {
        c.close(force: true);
      }
    }
    throw Falha(erro is HandshakeException
        ? 'O computador não é o que foi pareado. Pareie de novo.'
        : 'Sem resposta do computador. O Pocket Team está aberto e na mesma rede?');
  }
}
