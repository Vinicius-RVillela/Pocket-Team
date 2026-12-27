/// A mini câmera: o escritório ao vivo, com o nome e a tarefa escritos em cima de cada agente.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ligacao.dart';
import 'telas.dart';
import 'video.dart';

const _tela = MethodChannel('pocketteam/tela');

class TelaCamera extends StatefulWidget {
  const TelaCamera({super.key, required this.computador});
  final Computador computador;

  @override
  State<TelaCamera> createState() => _TelaCamera();
}

/// O que o desenho mostra: a imagem, quem está nela e quanto se aproximou.
class _Cena extends ChangeNotifier {
  ui.Image? imagem;
  List<Map<String, dynamic>> agentes = const [];
  int? seguindo;
  double zoom = 1;
  Offset centro = const Offset(0.5, 0.5);

  void redesenhar() => notifyListeners();

  /// O meio não deixa aparecer nada de fora do quadro.
  Offset preso(Offset c, double z) =>
      Offset(c.dx.clamp(0.5 / z, 1 - 0.5 / z), c.dy.clamp(0.5 / z, 1 - 0.5 / z));
}

class _TelaCamera extends State<TelaCamera> with WidgetsBindingObserver {
  final _cena = _Cena();
  HttpVideo? _video;
  StreamSubscription<List<int>>? _ouvindo;
  Timer? _religar;
  Timer? _vigia;
  Quadro? _esperando;
  bool _decodificando = false;
  bool _ligando = false;
  bool _parado = false;
  bool _cheia = false;
  int _vez = 0;
  String _estado = 'Ligando a câmera…';
  String _aviso = '';
  String _nome = '';
  int _sala = 0;
  final _horas = <int>[];
  final _relogio = Stopwatch()..start();
  int _ultimo = 0;
  int _porSegundo = 0;
  double _zoomAntes = 1;
  Offset _pontoAntes = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tela.invokeMethod('acesa', true);
    _vigia = Timer.periodic(const Duration(seconds: 1), (_) => _medir());
    _ligar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vigia?.cancel();
    _desligar();
    _tela.invokeMethod('acesa', false);
    if (_cheia) _deitar(false);
    _cena.imagem?.dispose();
    _cena.dispose();
    super.dispose();
  }

  /// Em segundo plano o vídeo para: não gasta bateria nem faz o notebook filmar à toa.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) {
      _parado = false;
      _ligar();
    } else if (estado == AppLifecycleState.paused ||
        estado == AppLifecycleState.hidden) {
      _parado = true;
      _desligar();
    }
  }

  void _desligar() {
    _vez++;
    _religar?.cancel();
    _ouvindo?.cancel();
    _ouvindo = null;
    _video?.fechar();
    _video = null;
    _ligando = false;
  }

  Future<void> _ligar() async {
    if (_ligando || _ouvindo != null || _parado || !mounted) return;
    _ligando = true;
    final vez = ++_vez;
    try {
      final video = await widget.computador.assistir();
      // Enquanto ligava, a tela foi embora ou o vídeo foi desligado.
      if (vez != _vez || !mounted) {
        video.fechar();
        return;
      }
      _video = video;
      final pacotes = Pacotes();
      // O computador manda algo pelo menos a cada segundo: cinco calados é ligação morta.
      _ouvindo = video.pedacos.timeout(const Duration(seconds: 5)).listen(
          (pedaco) {
        try {
          final q = pacotes.juntar(pedaco);
          if (q != null) _chegou(q);
        } on FormatException {
          _caiu();
        }
      }, onError: (Object _) => _caiu(), onDone: _caiu);
    } on Falha catch (f) {
      if (vez != _vez || !mounted) return;
      setState(() => _estado = f.texto);
      // Celular retirado: insistir não adianta.
      if (f.codigo != 401) {
        _religar = Timer(const Duration(seconds: 2), _ligar);
      }
    } finally {
      if (vez == _vez) _ligando = false;
    }
  }

  /// A ligação caiu (ou chegou aos dez minutos): volta sozinha, com o último quadro na tela.
  void _caiu() {
    _desligar();
    if (!mounted) return;
    setState(() => _estado = 'Reconectando…');
    _religar = Timer(const Duration(milliseconds: 600), _ligar);
  }

  /// Decodifica um de cada vez, sempre o mais novo: atraso não se acumula.
  Future<void> _chegou(Quadro q) async {
    _ultimo = _relogio.elapsedMilliseconds;
    if (_decodificando) {
      _esperando = q;
      return;
    }
    _decodificando = true;
    try {
      ui.Image? nova;
      if (q.jpg.isNotEmpty) {
        final leitor = await ui.instantiateImageCodec(q.jpg);
        nova = (await leitor.getNextFrame()).image;
        leitor.dispose();
      }
      if (!mounted) {
        nova?.dispose();
        return;
      }
      _mostrar(q.legenda, nova);
    } on Object {
      // Um quadro estragado não derruba o vídeo.
    } finally {
      _decodificando = false;
    }
    final proximo = _esperando;
    _esperando = null;
    if (proximo != null && mounted) _chegou(proximo);
  }

  void _mostrar(Map<String, dynamic> legenda, ui.Image? nova) {
    final aviso = '${legenda['aviso'] ?? ''}';
    final nome = '${legenda['nome'] ?? ''}';
    final sala = (legenda['sala'] as num? ?? 0).toInt();
    if (nova != null) {
      _cena.imagem?.dispose();
      _cena.imagem = nova;
      _horas.add(_relogio.elapsedMilliseconds);
    }
    _cena.agentes = lista(legenda['agentes']);
    final alvo =
        _cena.agentes.where((a) => _id(a) == _cena.seguindo && a['visivel'] == true).firstOrNull;
    if (alvo != null) {
      // Segue devagar, para a imagem não tremer quando o boneco anda.
      final onde = Offset((alvo['x'] as num).toDouble(), (alvo['y'] as num).toDouble() + 0.08);
      _cena.centro = _cena.preso(Offset.lerp(_cena.centro, onde, 0.12)!, _cena.zoom);
    }
    _cena.redesenhar();
    // A lista só se refaz quando o que está escrito muda.
    final escrito = '$sala|$nome|$aviso|${_cena.agentes.map((a) => '${a['id']}${a['nome']}${a['fazendo']}${a['alvo']}${a['rodando']}')}';
    if (escrito != _escrito || _estado.isNotEmpty) {
      _escrito = escrito;
      setState(() {
        _estado = '';
        _aviso = aviso;
        _nome = nome;
        _sala = sala;
      });
    }
  }

  String _escrito = '';

  void _medir() {
    if (!mounted || _parado) return;
    final agora = _relogio.elapsedMilliseconds;
    var vao = 0;
    for (var i = 1; i < _horas.length; i++) {
      vao = max(vao, _horas[i] - _horas[i - 1]);
    }
    final n = _horas.where((h) => h > agora - 1000).length;
    if (_horas.isNotEmpty && agora % 5000 < 1000) {
      debugPrint('camera: $n quadros no ultimo segundo, maior vao $vao ms');
    }
    _horas.removeWhere((h) => h < agora - 5000);
    final calado = _ouvindo != null && agora - _ultimo > 3000;
    setState(() {
      _porSegundo = n;
      if (calado) {
        _estado = 'O computador não está mandando imagem. Deixe a janela do Pocket Team aberta.';
      }
    });
  }

  Future<void> _deitar(bool cheia) async {
    await SystemChrome.setPreferredOrientations(cheia
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : []);
    await SystemChrome.setEnabledSystemUIMode(
        cheia ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  void _telaCheia(bool cheia) {
    setState(() => _cheia = cheia);
    _deitar(cheia);
  }

  int _id(Map<String, dynamic> a) => (a['id'] as num).toInt();

  void _seguir(int? id) {
    setState(() {
      _cena.seguindo = _cena.seguindo == id ? null : id;
      if (_cena.seguindo == null) {
        _cena.zoom = 1;
        _cena.centro = const Offset(0.5, 0.5);
      } else {
        _cena.zoom = max(_cena.zoom, 2.2);
        final a = _cena.agentes.where((a) => _id(a) == id).firstOrNull;
        if (a != null) {
          _cena.centro = _cena.preso(
              Offset((a['x'] as num).toDouble(), (a['y'] as num).toDouble() + 0.08), _cena.zoom);
        }
      }
    });
    _cena.redesenhar();
  }

  /// Abre a conversa do agente. O vídeo descansa enquanto ela está na frente.
  Future<void> _conversar(Map<String, dynamic> quem) async {
    final c = widget.computador;
    try {
      final agentes = lista(await c.pedir('GET', '/v1/projetos/$_sala/agentes'));
      final salas = lista(await c.pedir('GET', '/v1/projetos'));
      final agente = agentes.where((a) => a['id'] == _id(quem)).firstOrNull;
      if (agente == null || !mounted) return;
      _parado = true;
      _desligar();
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => Agente(
                  computador: c,
                  sala: _sala,
                  privada: salas.any((s) => s['id'] == _sala && s['privado'] == true),
                  agente: agente)));
      _parado = false;
      _ligar();
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    }
  }

  Widget _filme() => LayoutBuilder(builder: (context, limite) {
        final t = limite.biggest;
        return GestureDetector(
          onScaleStart: (g) {
            _zoomAntes = _cena.zoom;
            // O ponto do quadro que está debaixo dos dedos.
            _pontoAntes = _cena.centro +
                Offset((g.localFocalPoint.dx / t.width - 0.5) / _cena.zoom,
                    (g.localFocalPoint.dy / t.height - 0.5) / _cena.zoom);
          },
          onScaleUpdate: (g) {
            // Mexer com o dedo solta quem estava sendo seguido.
            if (_cena.seguindo != null && (g.pointerCount > 1 || g.focalPointDelta.distance > 4)) {
              setState(() => _cena.seguindo = null);
            }
            final z = (_zoomAntes * g.scale).clamp(1.0, 4.0);
            final c = _pontoAntes -
                Offset((g.localFocalPoint.dx / t.width - 0.5) / z,
                    (g.localFocalPoint.dy / t.height - 0.5) / z);
            _cena.zoom = z;
            _cena.centro = _cena.preso(c, z);
            _cena.redesenhar();
          },
          onDoubleTap: () {
            setState(() => _cena.seguindo = null);
            _cena.zoom = _cena.zoom > 1.05 ? 1 : 2;
            _cena.centro = _cena.preso(_cena.centro, _cena.zoom);
            _cena.redesenhar();
          },
          child: ClipRect(child: CustomPaint(size: t, painter: _Pintor(_cena))),
        );
      });

  Widget _video16por9() => AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(fit: StackFit.expand, children: [
            _filme(),
            if (_estado.isNotEmpty || _aviso.isNotEmpty)
              IgnorePointer(
                child: Container(
                  alignment: Alignment.center,
                  color: Colors.black54,
                  padding: const EdgeInsets.all(20),
                  child: Text(_estado.isNotEmpty ? _estado : _aviso,
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                ),
              ),
            Positioned(
              left: 8,
              top: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.circle, size: 9, color: _estado.isEmpty ? Colors.redAccent : Colors.grey),
                    const SizedBox(width: 5),
                    Text(_estado.isEmpty ? 'AO VIVO · $_porSegundo q/s' : 'PARADO',
                        style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ]),
                ),
              ),
            ),
            Positioned(
              right: 4,
              bottom: 4,
              child: IconButton.filledTonal(
                  tooltip: _cheia ? 'Sair da tela cheia' : 'Tela cheia',
                  icon: Icon(_cheia ? Icons.fullscreen_exit : Icons.fullscreen),
                  onPressed: () => _telaCheia(!_cheia)),
            ),
          ]),
        ),
      );

  Widget _quem() {
    final trabalhando = _cena.agentes.where((a) => a['rodando'] == true).length;
    final ordenados = [..._cena.agentes]..sort((a, b) =>
        (b['rodando'] == true ? 1 : 0) - (a['rodando'] == true ? 1 : 0));
    return ListView(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(
              trabalhando == 0
                  ? 'Ninguém trabalhando agora'
                  : trabalhando == 1
                      ? '1 agente trabalhando'
                      : '$trabalhando agentes trabalhando',
              style: Theme.of(context).textTheme.titleMedium)),
      for (final a in ordenados)
        ListTile(
          leading: CircleAvatar(
              backgroundColor: cor(a['cor']),
              child: a['rodando'] == true
                  ? const Icon(Icons.keyboard, color: Colors.white)
                  : Text('${a['nome']}'.characters.first, style: const TextStyle(color: Colors.white))),
          title: Text('${a['nome']}'),
          subtitle: Text(fazendo(a), maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
              tooltip: _cena.seguindo == _id(a) ? 'Parar de acompanhar' : 'Acompanhar na câmera',
              isSelected: _cena.seguindo == _id(a),
              icon: const Icon(Icons.center_focus_weak),
              selectedIcon: const Icon(Icons.center_focus_strong),
              onPressed: a['visivel'] == true || _cena.seguindo == _id(a) ? () => _seguir(_id(a)) : null),
          onTap: () => _conversar(a),
        ),
      const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
              'Aproxime com dois dedos. Toque no alvo ao lado de um agente para a câmera acompanhar, ou no nome dele para conversar.',
              textAlign: TextAlign.center)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_cheia) {
      return PopScope(
          canPop: false,
          onPopInvokedWithResult: (saiu, _) => _telaCheia(false),
          child: Scaffold(backgroundColor: Colors.black, body: Center(child: _video16por9())));
    }
    return Scaffold(
      appBar: AppBar(title: Text(_nome.isEmpty ? 'Câmera' : 'Câmera · $_nome')),
      body: SafeArea(
          top: false,
          child: Column(children: [_video16por9(), Expanded(child: _quem())])),
    );
  }
}

Color cor(dynamic hexa) =>
    Color(0xff000000 | (int.tryParse('$hexa'.replaceFirst('#', ''), radix: 16) ?? 0x5b3fc4));

/// "Mudando main.rs", "Pensando" ou "Livre".
String fazendo(Map<String, dynamic> a) {
  if (a['rodando'] != true) return 'Livre';
  final o = '${a['fazendo']}', alvo = '${a['alvo']}';
  if (o.isEmpty) return 'Trabalhando';
  return alvo.isEmpty || o.contains(alvo) ? o : '$o · $alvo';
}

/// O quadro, aproximado como a pessoa quiser, e os nomes por cima, sempre do mesmo tamanho.
class _Pintor extends CustomPainter {
  _Pintor(this.cena) : super(repaint: cena);
  final _Cena cena;

  @override
  void paint(Canvas tela, Size t) {
    final imagem = cena.imagem;
    if (imagem == null) return;
    final z = cena.zoom, c = cena.centro;
    final largura = imagem.width / z, altura = imagem.height / z;
    tela.drawImageRect(
        imagem,
        Rect.fromLTWH(c.dx * imagem.width - largura / 2, c.dy * imagem.height - altura / 2, largura, altura),
        Offset.zero & t,
        Paint()..filterQuality = FilterQuality.medium);
    final postos = <Rect>[];
    final visiveis = cena.agentes.where((a) => a['visivel'] == true).toList()
      ..sort((a, b) => (b['y'] as num).compareTo(a['y'] as num));
    final grande = (t.width / 400).clamp(1.0, 1.6);
    for (final a in visiveis) {
      final x = (((a['x'] as num) - c.dx) * z + 0.5) * t.width;
      final y = (((a['y'] as num) - c.dy) * z + 0.5) * t.height;
      if (x < 0 || x > t.width || y < 0 || y > t.height) continue;
      final trabalha = a['rodando'] == true;
      final texto = TextPainter(
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 2,
          ellipsis: '…',
          text: TextSpan(
              style: TextStyle(color: Colors.white, fontSize: 10 * grande, height: 1.2),
              children: [
                TextSpan(text: '● ', style: TextStyle(color: cor(a['cor']))),
                TextSpan(text: '${a['nome']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                if (trabalha)
                  TextSpan(text: '\n${fazendo(a)}', style: const TextStyle(color: Color(0xffb8ffcf))),
              ]))
        ..layout(maxWidth: min(150 * grande, t.width / 2));
      var caixa = Rect.fromLTWH(
          (x - texto.width / 2 - 5).clamp(0, max(0, t.width - texto.width - 10)),
          y - texto.height - 8,
          texto.width + 10,
          texto.height + 4);
      // Um nome não tapa o outro: o de trás sobe.
      for (var i = 0; i < 6 && postos.any(caixa.overlaps); i++) {
        caixa = caixa.shift(Offset(0, -caixa.height - 1));
      }
      if (caixa.top < 0) caixa = caixa.shift(Offset(0, -caixa.top));
      postos.add(caixa);
      final forma = RRect.fromRectAndRadius(caixa, const Radius.circular(8));
      tela.drawRRect(forma, Paint()..color = const Color(0xd01b1730));
      if (trabalha) {
        tela.drawRRect(
            forma,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = const Color(0xff3ddc84));
      }
      texto.paint(tela, Offset(caixa.left + 5 + (caixa.width - 10 - texto.width) / 2, caixa.top + 2));
      texto.dispose();
    }
  }

  @override
  bool shouldRepaint(_Pintor velho) => false;
}
