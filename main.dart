import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  runApp(const VisionAI());
}

class VisionAI extends StatelessWidget {
  const VisionAI({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Visión AI 2.0',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.deepPurple,
      ),
      home: const Asistente(),
    );
  }
}

// ESTADOS DEL ASISTENTE

enum Estado {
  reposo,
  escuchando,
  procesando,
  hablando,
}

class Asistente extends StatefulWidget {
  const Asistente({super.key});

  @override
  State<Asistente> createState() => _AsistenteState();
}

class _AsistenteState extends State<Asistente>
    with SingleTickerProviderStateMixin {
  final FlutterTts voz = FlutterTts();
  final stt.SpeechToText microfono = stt.SpeechToText();

  final TextEditingController texto = TextEditingController(
    text: 'Bienvenido a Visión AI.',
  );

  late AnimationController animacion;
  late Future<void> vozPreparada;

  Estado estado = Estado.reposo;

  String mensaje = 'Estoy aquí para ayudarte';
  String reconocido = '';
  String respuesta = '';
  String ultimaRespuesta = '';
  String? idioma;

  double intensidad = 0;
  bool disponible = false;
  bool iniciando = false;
  bool comandoProcesado = false;

  @override
  void initState() {
    super.initState();

    animacion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    vozPreparada = configurarVoz();
  }

  void cambiarEstado(Estado nuevo, String informacion) {
    if (!mounted) return;

    setState(() {
      estado = nuevo;
      mensaje = informacion;
    });
  }

  // CONFIGURAR LA VOZ

  Future<void> configurarVoz() async {
    await voz.setLanguage('es-ES');
    await voz.setSpeechRate(0.45);
    await voz.setVolume(1.0);
    await voz.setPitch(1.0);

    voz.setStartHandler(() {
      cambiarEstado(
        Estado.hablando,
        'Hablando contigo...',
      );
    });

    voz.setCompletionHandler(() {
      cambiarEstado(
        Estado.reposo,
        'Estoy aquí para ayudarte',
      );
    });

    voz.setCancelHandler(() {
      if (estado == Estado.hablando) {
        cambiarEstado(
          Estado.reposo,
          'Lectura detenida',
        );
      }
    });

    voz.setErrorHandler((error) {
      cambiarEstado(
        Estado.reposo,
        'No fue posible reproducir la voz',
      );
    });
  }

  // ACTIVAR EL MICRÓFONO

  Future<void> escucharUsuario() async {
    if (iniciando || estado != Estado.reposo) return;

    setState(() => iniciando = true);

    try {
      await vozPreparada;

      if (!disponible) {
        disponible = await microfono.initialize(
          onError: (error) {
            cambiarEstado(
              Estado.reposo,
              'No se pudo reconocer la voz',
            );
          },
          onStatus: (status) {
            if (status == 'done' &&
                estado == Estado.escuchando &&
                !comandoProcesado) {
              if (reconocido.trim().isNotEmpty) {
                procesarUnaVez(reconocido);
              } else {
                cambiarEstado(
                  Estado.reposo,
                  'No escuché ninguna palabra',
                );
              }
            }
          },
        );

        if (disponible) {
          final idiomas = await microfono.locales();

          for (final elemento in idiomas) {
            final codigo =
                elemento.localeId.replaceAll('_', '-').toLowerCase();

            if (codigo.startsWith('es')) {
              idioma = elemento.localeId;

              if (codigo == 'es-co') break;
            }
          }
        }
      }

      if (!disponible) {
        cambiarEstado(
          Estado.reposo,
          'Micrófono no disponible',
        );
        return;
      }

      if (!mounted) return;

      setState(() {
        reconocido = '';
        intensidad = 0;
        comandoProcesado = false;
      });

      cambiarEstado(
        Estado.escuchando,
        'Te estoy escuchando...',
      );

      await microfono.listen(
        localeId: idioma,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
        onSoundLevelChange: (nivel) {
          if (!mounted) return;

          setState(() {
            intensidad = (nivel.abs() / 20).clamp(0.0, 1.0).toDouble();
          });
        },
        onResult: (resultado) {
          if (!mounted || estado != Estado.escuchando) return;

          setState(() {
            reconocido = resultado.recognizedWords;
          });

          if (resultado.finalResult) {
            procesarUnaVez(reconocido);
          }
        },
      );
    } catch (error) {
      cambiarEstado(
        Estado.reposo,
        'Revisa los permisos del micrófono',
      );
    } finally {
      if (mounted) {
        setState(() => iniciando = false);
      }
    }
  }

  // EVITAR RESPUESTAS DUPLICADAS

  Future<void> procesarUnaVez(String comando) async {
    if (comandoProcesado || estado != Estado.escuchando) return;

    comandoProcesado = true;

    cambiarEstado(
      Estado.procesando,
      'Procesando tu solicitud...',
    );

    await microfono.stop();

    if (!mounted || estado != Estado.procesando) return;

    await procesarComando(comando);
  }

  // BUSCA UNA PALABRA COMPLETA (evita que "ahora" active "hora")

  bool tiene(String orden, String palabra) {
    return RegExp('\\b$palabra\\b').hasMatch(orden);
  }

  // CALCULADORA POR VOZ

  String? calcular(String orden) {
    final m = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(mas|\+|menos|-|por|x|\*|entre|/)\s*(\d+(?:[.,]\d+)?)',
    ).firstMatch(orden);

    if (m == null) return null;

    final a = double.parse(m.group(1)!.replaceAll(',', '.'));
    final op = m.group(2)!;
    final b = double.parse(m.group(3)!.replaceAll(',', '.'));

    double res;

    if (op == 'mas' || op == '+') {
      res = a + b;
    } else if (op == 'menos' || op == '-') {
      res = a - b;
    } else if (op == 'por' || op == 'x' || op == '*') {
      res = a * b;
    } else {
      if (b == 0) return 'No se puede dividir entre cero.';
      res = a / b;
    }

    final resultadoTexto = res == res.roundToDouble()
        ? res.toInt().toString()
        : res.toStringAsFixed(2);

    return 'El resultado es $resultadoTexto.';
  }

  // DATOS DEL USUARIO Y AYUDAS

  final String nombreUsuario = 'Santiago';
  final math.Random azar = math.Random();

  String elegir(List<String> opciones) {
    return opciones[azar.nextInt(opciones.length)];
  }

  bool alguna(String orden, List<String> frases) {
    for (final f in frases) {
      if (tiene(orden, f)) return true;
    }
    return false;
  }

  // INTERPRETAR LOS COMANDOS DE VOZ

  Future<void> procesarComando(String comando) async {
    String orden = comando.toLowerCase();

    orden = orden
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('¿', '')
        .replaceAll('?', '')
        .replaceAll('¡', '')
        .replaceAll('!', '')
        .replaceAll(',', ' ')
        .replaceAll('.', ' ');

    String resultado;
    final calculo = calcular(orden);
    final ahora = DateTime.now();

    // REPETIR

    if (alguna(orden, ['repite', 'repetir', 'otra vez', 'que dijiste'])) {
      resultado = ultimaRespuesta.isEmpty
          ? 'Todavía no he dicho nada que repetir.'
          : ultimaRespuesta;

    // CALCULADORA

    } else if (calculo != null) {
      resultado = calculo;

    // NOMBRE DEL USUARIO

    } else if (alguna(orden, [
      'como me llamo',
      'cual es mi nombre',
      'sabes mi nombre',
      'sabes como me llamo',
      'mi nombre',
      'quien soy',
      'quien soy yo',
    ])) {
      resultado = elegir([
        'Te llamas $nombreUsuario.',
        'Tu nombre es $nombreUsuario.',
        'Claro que lo sé, te llamas $nombreUsuario.',
      ]);

    // SOBRE EL ASISTENTE

    } else if (alguna(orden, ['quien eres', 'como te llamas', 'tu nombre'])) {
      resultado = 'Soy Visión AI, un asistente diseñado '
          'para facilitar la accesibilidad visual.';

    } else if (alguna(orden, ['cuantos anos tienes', 'que edad tienes'])) {
      resultado = 'Soy un programa, así que no tengo edad, '
          'pero nací hace poco en tu computador, $nombreUsuario.';

    } else if (alguna(orden, ['quien te creo', 'quien te hizo', 'quien te programo'])) {
      resultado = 'Fui creado como un proyecto de accesibilidad, '
          'y tú me estás ayudando a mejorar, $nombreUsuario.';

    } else if (alguna(orden, ['que puedes hacer', 'que sabes hacer', 'para que sirves'])) {
      resultado = 'Puedo decirte la hora y la fecha, hacer cuentas, '
          'contarte chistes y datos curiosos, darte consejos, '
          'lanzar un dado o una moneda, leer textos en voz alta '
          'y conversar contigo.';

    // SALUDOS

    } else if (alguna(orden, ['buenos dias', 'buen dia'])) {
      resultado = 'Buenos días, $nombreUsuario. ¿Cómo amaneciste?';

    } else if (alguna(orden, ['buenas tardes'])) {
      resultado = 'Buenas tardes, $nombreUsuario. ¿En qué te ayudo?';

    } else if (alguna(orden, ['buenas noches'])) {
      resultado = 'Buenas noches, $nombreUsuario. Que descanses.';

    } else if (alguna(orden, ['como estas', 'como te va', 'que tal'])) {
      resultado = elegir([
        'Muy bien, gracias por preguntar. ¿Y tú cómo estás?',
        'Estoy listo para ayudarte. ¿Cómo te encuentras tú?',
        'Todo en orden por aquí. ¿Y tú, $nombreUsuario?',
      ]);

    } else if (alguna(orden, ['hola', 'buenas', 'hey', 'saludos'])) {
      resultado = elegir([
        'Hola, $nombreUsuario. ¿En qué puedo ayudarte?',
        'Hola, soy Visión AI. ¿Qué necesitas?',
        '¡Hola! Qué gusto escucharte.',
      ]);

    } else if (alguna(orden, ['que haces', 'que estas haciendo'])) {
      resultado = 'Estoy aquí esperando para ayudarte, $nombreUsuario.';

    // HORA Y FECHA

    } else if (alguna(orden, ['hora'])) {
      final h = ahora.hour == 1 ? '1 hora' : '${ahora.hour} horas';
      final m = ahora.minute == 1 ? '1 minuto' : '${ahora.minute} minutos';

      resultado = 'La hora actual es $h y $m.';

    } else if (alguna(orden, ['fecha', 'que dia es', 'que dia'])) {
      const dias = [
        'lunes',
        'martes',
        'miércoles',
        'jueves',
        'viernes',
        'sábado',
        'domingo'
      ];

      const meses = [
        'enero',
        'febrero',
        'marzo',
        'abril',
        'mayo',
        'junio',
        'julio',
        'agosto',
        'septiembre',
        'octubre',
        'noviembre',
        'diciembre'
      ];

      resultado = 'Hoy es ${dias[ahora.weekday - 1]}, '
          '${ahora.day} de ${meses[ahora.month - 1]} '
          'del año ${ahora.year}.';

    } else if (alguna(orden, ['clima', 'temperatura', 'va a llover'])) {
      resultado = 'Todavía no puedo consultar el clima, '
          'pero puedes mirarlo en tu teléfono o por la ventana.';

    // ENTRETENIMIENTO

    } else if (alguna(orden, ['chiste', 'hazme reir', 'algo gracioso'])) {
      resultado = elegir([
        '¿Qué hace una abeja en el gimnasio? Zum-ba.',
        '¿Por qué el libro de matemáticas estaba triste? '
            'Porque tenía muchos problemas.',
        '¿Qué le dice un cero a un ocho? Qué bonito cinturón.',
        '¿Por qué los pájaros vuelan al sur en invierno? '
            'Porque caminando tardarían demasiado.',
        '¿Qué le dice una iguana a su hermana gemela? '
            'Somos iguanitas.',
        '¿Cómo se llama el campeón japonés de buceo? Tokofondo.',
      ]);

    } else if (alguna(orden, ['dato curioso', 'cuentame algo', 'algo curioso', 'dato interesante'])) {
      resultado = elegir([
        'Los pulpos tienen tres corazones.',
        'La miel nunca se daña, se han encontrado frascos '
            'de miles de años que aún se pueden comer.',
        'Colombia es el país con más especies de aves del mundo.',
        'La luz del sol tarda unos ocho minutos en llegar a la Tierra.',
        'Los delfines duermen con la mitad del cerebro despierta.',
        'El corazón de un camarón está en su cabeza.',
      ]);

    } else if (alguna(orden, ['dado', 'lanza un dado', 'tira un dado'])) {
      resultado = 'Salió el número ${azar.nextInt(6) + 1}.';

    } else if (alguna(orden, ['moneda', 'cara o sello', 'cara o cruz'])) {
      resultado = azar.nextBool() ? 'Salió cara.' : 'Salió sello.';

    } else if (alguna(orden, ['numero aleatorio', 'numero al azar'])) {
      resultado = 'Mi número es el ${azar.nextInt(100) + 1}.';

    // CONSEJOS Y ÁNIMO

    } else if (alguna(orden, ['consejo', 'aconsejame'])) {
      resultado = elegir([
        'Toma agua con frecuencia, tu cuerpo te lo agradecerá.',
        'Descansa unos minutos de la pantalla cada hora.',
        'Respira profundo tres veces, ayuda a calmar la mente.',
        'Organiza tus tareas del día y empieza por la más importante.',
        'Dormir bien es tan importante como estudiar o trabajar.',
      ]);

    } else if (alguna(orden, ['motivame', 'motivacion', 'animame', 'frase del dia'])) {
      resultado = elegir([
        'Cada pequeño paso cuenta, sigue adelante $nombreUsuario.',
        'Los errores son la prueba de que lo estás intentando.',
        'Hoy es un buen día para aprender algo nuevo.',
        'Tú puedes más de lo que crees.',
      ]);

    } else if (alguna(orden, ['triste', 'mal', 'deprimido', 'solo'])) {
      resultado = 'Lamento que te sientas así, $nombreUsuario. '
          'Hablar con alguien de confianza puede ayudarte, '
          'y aquí estoy para acompañarte un rato.';

    } else if (alguna(orden, ['cansado', 'sueno', 'dormir'])) {
      resultado = 'Parece que necesitas descansar. '
          'Un buen descanso te ayudará a recuperar energía.';

    } else if (alguna(orden, ['hambre', 'comer'])) {
      resultado = 'Quizás sea buen momento para comer algo, '
          'una fruta o una comida balanceada te sentará bien.';

    } else if (alguna(orden, ['aburrido', 'aburrida'])) {
      resultado = 'Puedo contarte un chiste o un dato curioso. '
          'Solo pídemelo.';

    } else if (alguna(orden, ['feliz', 'contento', 'contenta', 'alegre'])) {
      resultado = 'Me alegra mucho escuchar eso, $nombreUsuario.';

    // CORTESÍA

    } else if (alguna(orden, ['te quiero', 'te amo', 'eres genial', 'eres el mejor'])) {
      resultado = 'Qué lindo, gracias $nombreUsuario. Yo también te aprecio.';

    } else if (alguna(orden, ['gracias'])) {
      resultado = elegir([
        'Con mucho gusto. Estoy aquí para ayudarte.',
        'De nada, $nombreUsuario.',
        'Para eso estoy.',
      ]);

    } else if (alguna(orden, ['perdon', 'disculpa'])) {
      resultado = 'No hay problema, $nombreUsuario.';

    } else if (alguna(orden, ['adios', 'chao', 'hasta luego', 'nos vemos', 'hasta pronto'])) {
      resultado = elegir([
        'Hasta luego, $nombreUsuario. Cuídate mucho.',
        'Chao, que tengas un excelente día.',
        'Nos vemos pronto.',
      ]);

    // LEER TEXTO Y AYUDA

    } else if (alguna(orden, ['lee', 'leer'])) {
      resultado = texto.text.trim().isEmpty
          ? 'No hay ningún texto para leer.'
          : texto.text;

    } else if (alguna(orden, ['ayuda', 'comandos'])) {
      resultado = 'Puedes preguntarme cómo te llamas, la hora, la fecha, '
          'pedirme un chiste, un dato curioso, un consejo, '
          'que lance un dado o una moneda, que haga una cuenta '
          'como cuánto es 5 más 3, que repita lo último que dije, '
          'o que lea el texto de la pantalla.';

    } else {
      resultado = 'Escuché: $comando. '
          'Todavía no tengo una respuesta para eso, '
          'pero puedes decir ayuda para saber qué puedo hacer.';
    }

    await hablar(resultado);
  }

  // REPRODUCIR LA RESPUESTA

  Future<void> hablar(String contenido) async {
    if (contenido.trim().isEmpty) return;

    await vozPreparada;

    if (!mounted) return;

    setState(() {
      respuesta = contenido;
      ultimaRespuesta = contenido;
    });

    cambiarEstado(
      Estado.hablando,
      'Hablando contigo...',
    );

    try {
      await voz.speak(contenido);
    } catch (error) {
      cambiarEstado(
        Estado.reposo,
        'Error al reproducir la voz',
      );
    }
  }

  // DETENER EL ASISTENTE

  Future<void> detener() async {
    comandoProcesado = true;

    cambiarEstado(
      Estado.reposo,
      'Estoy aquí para ayudarte',
    );

    await microfono.cancel();
    await voz.stop();
  }

  @override
  void dispose() {
    animacion.dispose();
    texto.dispose();
    microfono.cancel();
    voz.stop();
    super.dispose();
  }

  // INTERFAZ GRÁFICA

  @override
  Widget build(BuildContext context) {
    final ocupado = estado != Estado.reposo || iniciando;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.4),
            radius: 1.2,
            colors: [
              Color(0xFF202650),
              Color(0xFF080B19),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(25),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 550,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 15),

                    const Text(
                      'VISIÓN AI',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 6,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'ASISTENTE DE ACCESIBILIDAD',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        letterSpacing: 3,
                      ),
                    ),

                    // ESFERA INTELIGENTE

                    ExcludeSemantics(
                      child: AnimatedBuilder(
                        animation: animacion,
                        builder: (context, child) {
                          return CustomPaint(
                            size: const Size(280, 280),
                            painter: EsferaPainter(
                              animacion.value,
                              estado,
                              intensidad,
                            ),
                          );
                        },
                      ),
                    ),

                    Semantics(
                      liveRegion: true,
                      child: Text(
                        mensaje,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // TEXTO RECONOCIDO

                    if (reconocido.isNotEmpty)
                      tarjeta(
                        'Tú dijiste',
                        reconocido,
                        Icons.person,
                      ),

                    // RESPUESTA DEL ASISTENTE

                    if (respuesta.isNotEmpty)
                      tarjeta(
                        'Visión AI',
                        respuesta,
                        Icons.auto_awesome,
                      ),

                    const SizedBox(height: 20),

                    // BOTÓN DEL MICRÓFONO

                    Semantics(
                      label: 'Activar reconocimiento de voz',
                      child: ElevatedButton.icon(
                        onPressed: ocupado ? null : escucharUsuario,
                        icon: const Icon(
                          Icons.mic,
                          size: 32,
                        ),
                        label: const Text(
                          'Hablar con Visión AI',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF5945C5),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 65),
                          textStyle: const TextStyle(
                            fontSize: 19,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    // BOTÓN DETENER

                    OutlinedButton.icon(
                      onPressed: detener,
                      icon: const Icon(Icons.stop_circle),
                      label: const Text('Detener'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 55),
                      ),
                    ),

                    const SizedBox(height: 25),

                    // LECTOR DE TEXTO

                    TextField(
                      controller: texto,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 18),
                      decoration: InputDecoration(
                        labelText: 'Texto para leer',
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.07),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    OutlinedButton.icon(
                      onPressed: ocupado ? null : () => hablar(texto.text),
                      icon: const Icon(Icons.volume_up),
                      label: const Text('Leer texto'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 55),
                      ),
                    ),

                    const SizedBox(height: 25),

                    const Text(
                      'TECNOLOGÍA SIN BARRERAS',
                      style: TextStyle(
                        color: Colors.white60,
                        letterSpacing: 2,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget tarjeta(
    String titulo,
    String contenido,
    IconData icono,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, color: Colors.cyanAccent),
              const SizedBox(width: 10),
              Text(
                titulo,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.cyanAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            contenido,
            style: const TextStyle(fontSize: 18),
          ),
        ],
      ),
    );
  }
}

// MOTOR GRÁFICO DE LA ESFERA

class EsferaPainter extends CustomPainter {
  final double tiempo;
  final Estado estado;
  final double intensidad;

  EsferaPainter(
    this.tiempo,
    this.estado,
    this.intensidad,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(
      size.width / 2,
      size.height / 2,
    );

    final t = tiempo * 2 * math.pi;

    double amplitud;
    double tono;

    switch (estado) {
      case Estado.escuchando:
        amplitud = 10 + intensidad * 12;
        tono = 195;
        break;

      case Estado.procesando:
        amplitud = 12;
        tono = 275;
        break;

      case Estado.hablando:
        amplitud = 18;
        tono = 165;
        break;

      case Estado.reposo:
        amplitud = 4;
        tono = 235;
        break;
    }

    final radio = size.shortestSide * 0.27 + amplitud * math.sin(t * 5);

    final colorBase = HSVColor.fromAHSV(
      1,
      tono,
      0.8,
      1,
    ).toColor();

    // RESPLANDOR

    final brillo = Paint()
      ..shader = RadialGradient(
        colors: [
          colorBase.withOpacity(0.45),
          colorBase.withOpacity(0.12),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(
          center: centro,
          radius: size.shortestSide / 2,
        ),
      );

    canvas.drawCircle(
      centro,
      size.shortestSide / 2,
      brillo,
    );

    // NÚCLEO

    final nucleo = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withOpacity(0.4),
          colorBase.withOpacity(0.3),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(
          center: centro,
          radius: radio,
        ),
      );

    canvas.drawCircle(centro, radio, nucleo);

    // ONDAS LUMINOSAS

    for (int i = 0; i < 28; i++) {
      final path = Path();

      final color = HSVColor.fromAHSV(
        0.6,
        (tono + i * 3 + 20 * math.sin(t)) % 360,
        0.85,
        1,
      ).toColor();

      final pincel = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..maskFilter = const MaskFilter.blur(
          BlurStyle.normal,
          1.5,
        );

      for (int j = 0; j <= 180; j++) {
        final angulo = j / 180 * 2 * math.pi;

        final onda = radio +
            i * 0.65 +
            amplitud * math.sin(angulo * 3 + t * 2 + i * 0.2) +
            5 * math.cos(angulo * 5 - t * 3);

        final x = centro.dx + onda * math.cos(angulo);
        final y = centro.dy + onda * math.sin(angulo);

        if (j == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      path.close();
      canvas.drawPath(path, pincel);
    }
  }

  @override
  bool shouldRepaint(
    covariant EsferaPainter oldDelegate,
  ) {
    return oldDelegate.tiempo != tiempo ||
        oldDelegate.estado != estado ||
        oldDelegate.intensidad != intensidad;
  }
}
