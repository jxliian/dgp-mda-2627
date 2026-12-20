// Pautas de calidad: prioriza las siguientes pautas: accesibilidad con etiquetas y controles
// táctiles amplios, diseño responsive, eliminar scroll evitable, centrar el
// concepto de cabecera, retirar subtítulos grises redundantes, reutilizar
// componentes y mantener el backend intacto salvo petición expresa.

import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'icon_action.dart';
import 'session_actions.dart';
import 'notice.dart';

/// Armazón común de todas las pantallas: avisos de estado arriba, una única
/// barra con el título y todas las acciones, y el contenido centrado debajo.
///
/// Hay una sola barra, siempre arriba y siempre con el mismo orden: volver a
/// la izquierda, el título en el centro y, a la derecha, primero las acciones
/// de la pantalla y después las de la sesión. Antes había dos barras, una
/// arriba y otra abajo, y las acciones cambiaban de sitio según la pantalla.
///
/// El título se marca como cabecera de la página para los lectores de pantalla
/// y el botón de volver aparece solo cuando hay sitio al que volver.
class PageShell extends StatelessWidget {
  const PageShell({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.headerAvatar,
    this.onHeaderPressed,
    this.headerActionLabel = 'Ir a la portada de acceso',
    this.centerHeader = false,
    this.actions = const [],
    this.session = true,
    this.actionsEnabled = true,
    this.showBackButton = true,
    this.maxContentWidth = Medidas.anchoMaximo,
    this.backButtonHeight = 76,
    this.backButtonIconSize = Medidas.dibujoDeBarra,
    this.backButtonFontSize = 22,
    this.fitContentToViewport = false,
  });

  final String title;
  final Widget child;
  final String? subtitle;

  /// Imagen opcional junto al título (por ejemplo, la foto del alumno cuando
  /// otra persona consulta su agenda).
  final Widget? headerAvatar;

  /// Convierte el grupo completo de logo y título en un único objetivo táctil.
  final VoidCallback? onHeaderPressed;
  final String headerActionLabel;

  /// Centra el avatar y el título en la barra, respetando la acción de volver.
  final bool centerHeader;

  /// Acciones propias de la pantalla. Van en la barra, antes de las de sesión.
  final List<Widget> actions;

  /// Si la barra incluye foto/ajustes, inicio y salir. Se apaga en las
  /// pantallas que todavía no tienen sesión iniciada.
  final bool session;

  /// Permite bloquear las acciones de cabecera durante un estado temporal.
  final bool actionsEnabled;

  /// Indica si la barra muestra el botón de volver.
  final bool showBackButton;

  /// Ancho opcional del contenido; las pantallas habituales conservan el
  /// máximo común y los teclados de tablet pueden aprovechar más espacio.
  final double maxContentWidth;

  /// Tamaño compartido del botón de volver, su flecha y su etiqueta.
  final double backButtonHeight;
  final double backButtonIconSize;
  final double backButtonFontSize;

  /// Da al contenido el espacio que queda tras la cabecera, sin scroll.
  /// Los controles de esa pantalla deben adaptar su tamaño a esas restricciones.
  final bool fitContentToViewport;

  /// Por debajo de [Pantalla.media] la barra viaja con el contenido: en un
  /// móvil con la letra muy ampliada, una barra fija con título y acciones se
  /// comería la pantalla entera.

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final encabezadoAlumno = session && state.student && state.user != null;
    final encabezadoAcompanante =
        session &&
        (state.user?.role == UserRole.parent ||
            state.user?.role == UserRole.staff);
    final barra = _Barra(
      title: title,
      subtitle: encabezadoAcompanante ? null : subtitle,
      headerAvatar:
          headerAvatar ??
          (encabezadoAlumno
              ? const SessionAvatar(size: Medidas.avatarCabeceraAlumno)
              : encabezadoAcompanante
              ? const SessionAvatar(size: Medidas.avatarCabeceraAlumno)
              : null),
      onHeaderPressed: onHeaderPressed,
      headerActionLabel: headerActionLabel,
      centerHeader: centerHeader || encabezadoAlumno || encabezadoAcompanante,
      actions: actions,
      session: session && state.user != null,
      actionsEnabled: actionsEnabled,
      showBackButton: showBackButton,
      backButtonHeight: backButtonHeight,
      backButtonIconSize: backButtonIconSize,
      backButtonFontSize: backButtonFontSize,
      fitContentToViewport: fitContentToViewport,
    );
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, restricciones) {
            final fija =
                fitContentToViewport ||
                restricciones.maxWidth >= Pantalla.media;
            return Column(
              children: [
                if (state.demo)
                  fitContentToViewport
                      ? MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.2,
                          child: const AvisoBanda('Modo demostración'),
                        )
                      : const AvisoBanda(_textoDemostracion),
                if (state.repository.offline ||
                    state.repository.pendingChanges > 0)
                  const SyncBanner(),
                if (state.taskReminders.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: restricciones.maxHeight * .35,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final reminder in state.taskReminders)
                            Notice(
                              reminder.message,
                              action: IconButton(
                                tooltip:
                                    'Cerrar aviso de ${reminder.task.title}',
                                onPressed: () =>
                                    state.dismissTaskReminder(reminder),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (fija) barra,
                Expanded(
                  child: fitContentToViewport
                      ? Padding(
                          padding: EdgeInsets.all(
                            restricciones.maxHeight < 500 ? 4 : 8,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: maxContentWidth,
                              ),
                              child: SizedBox.expand(child: child),
                            ),
                          ),
                        )
                      : _Contenido(
                          header: fija ? null : barra,
                          maxContentWidth: maxContentWidth,
                          child: child,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static const _textoDemostracion =
      'Modo demostración · Datos de prueba · Los cambios duran solo esta sesión';
}

/// Identifica la barra única de la pantalla; las pruebas la miden con ella.
const barraDePagina = ValueKey('barra-de-pagina');

class _Barra extends StatelessWidget {
  const _Barra({
    required this.title,
    required this.session,
    this.subtitle,
    this.headerAvatar,
    this.onHeaderPressed,
    this.headerActionLabel = 'Ir a la portada de acceso',
    this.centerHeader = false,
    this.actions = const [],
    this.actionsEnabled = true,
    required this.showBackButton,
    required this.backButtonHeight,
    required this.backButtonIconSize,
    required this.backButtonFontSize,
    this.fitContentToViewport = false,
  });

  final String title;
  final String? subtitle;
  final Widget? headerAvatar;
  final VoidCallback? onHeaderPressed;
  final String headerActionLabel;
  final bool centerHeader;
  final List<Widget> actions;
  final bool actionsEnabled;
  final bool showBackButton;
  final double backButtonHeight;
  final double backButtonIconSize;
  final double backButtonFontSize;
  final bool session;
  final bool fitContentToViewport;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tamanoPantalla = MediaQuery.sizeOf(context);
    final barraCompacta =
        tamanoPantalla.width < Pantalla.media || Pantalla.letraGrande(context);
    final margenVertical = tamanoPantalla.height < Pantalla.altoHolgado
        ? 6.0
        : barraCompacta
        ? 8.0
        : 12.0;
    final margenHorizontal = tamanoPantalla.width < Pantalla.compacta
        ? 12.0
        : 16.0;
    return Container(
      key: barraDePagina,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant,
            width: Medidas.trazo,
          ),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: margenHorizontal,
        vertical: margenVertical,
      ),
      child: LayoutBuilder(
        builder: (context, restricciones) {
          // Con la letra muy grande los botones de la barra con texto
          // ocupan tres filas y dejan sin sitio al contenido: pasan a iconos,
          // que conservan su nombre accesible.
          final alturaBaja =
              MediaQuery.sizeOf(context).height < Pantalla.altoHolgado;
          // En una pantalla baja ---la tablet del centro mide 800--- la barra
          // con rótulos se come una quinta parte del alto y deja al contenido
          // sin sitio. Se compacta, igual que ya hace la cabecera centrada.
          final estrecha =
              restricciones.maxWidth < Pantalla.media ||
              Pantalla.letraGrande(context) ||
              alturaBaja;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (centerHeader)
                Expanded(
                  child: _cabeceraCentrada(
                    context,
                    estrecha,
                    alturaBaja: alturaBaja,
                  ),
                )
              else ...[
                if (showBackButton) ...[
                  _volver(
                    context,
                    estrecha,
                    alturaBaja: alturaBaja,
                    enabled: actionsEnabled,
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(flex: 4, child: _cabecera(context, estrecha)),
                // Las acciones se reparten en varias líneas antes que
                // estrecharse: con la letra muy ampliada no caben todas en
                // una sola fila.
                Flexible(
                  flex: 6,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _acciones(enabled: actionsEnabled),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _cabeceraCentrada(
    BuildContext context,
    bool estrecha, {
    required bool alturaBaja,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final compactarVolver = estrecha || alturaBaja;
      final hayAccionesDerecha = session || actions.isNotEmpty;
      // Los anchos de abajo son los cómodos en una tablet. En un móvil, y más
      // con la letra del sistema ampliada, no caben: se acotan a una parte del
      // ancho real para que la fila no se salga de la pantalla.
      final anchoVolver = !showBackButton
          ? 0.0
          : (compactarVolver ? 64.0 : 150.0).clamp(
              0.0,
              constraints.maxWidth * .3,
            );
      final anchoAcciones = !hayAccionesDerecha
          ? 0.0
          : _anchoNecesarioAcciones(context).clamp(0.0, constraints.maxWidth);
      final desplazarAlCentro = (anchoAcciones - anchoVolver) / 2;
      final choqueConTitulo =
          hayAccionesDerecha &&
          _anchoNecesarioCabecera(context) +
                  anchoVolver +
                  anchoAcciones +
                  (showBackButton ? 16.0 : 0.0) >
              constraints.maxWidth;
      if (choqueConTitulo) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (showBackButton)
                  SizedBox(
                    width: anchoVolver,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _volver(
                        context,
                        compactarVolver,
                        alturaBaja: alturaBaja,
                        enabled: actionsEnabled,
                      ),
                    ),
                  ),
                Expanded(child: Center(child: _cabecera(context, estrecha))),
              ],
            ),
            if (hayAccionesDerecha)
              Align(
                alignment: Alignment.centerRight,
                child: _acciones(enabled: actionsEnabled),
              ),
          ],
        );
      }
      final alturaMinima = fitContentToViewport && alturaBaja
          ? 48.0
          : compactarVolver
          ? 64.0
          : backButtonHeight;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showBackButton)
            SizedBox(
              width: anchoVolver,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _volver(
                  context,
                  compactarVolver,
                  alturaBaja: alturaBaja,
                  enabled: actionsEnabled,
                ),
              ),
            ),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: alturaMinima),
              child: Center(
                child: Transform.translate(
                  offset: Offset(desplazarAlCentro, 0),
                  child: _cabecera(context, estrecha),
                ),
              ),
            ),
          ),
          if (hayAccionesDerecha)
            SizedBox(
              width: anchoAcciones,
              child: Align(
                alignment: Alignment.centerRight,
                child: _acciones(enabled: actionsEnabled),
              ),
            ),
        ],
      );
    },
  );

  Widget _acciones({required bool enabled}) => session
      ? SessionActions(enabled: enabled, extraActions: actions)
      : _filasAcciones(actions, spacing: 12, runSpacing: 8);

  int _cantidadAcciones(BuildContext context) {
    if (!session) return actions.length;
    final state = AppScope.of(context);
    final user = state.user;
    if (user == null) return actions.length;
    var cantidad = actions.length + 2; // Inicio y salir.
    if (user.role == UserRole.parent || user.role == UserRole.staff) {
      if (state.repository.canReadPredefinedTasks) cantidad++;
      if (state.repository.canReadPredefinedSteps) cantidad++;
    }
    return cantidad;
  }

  double _anchoNecesarioAcciones(BuildContext context) {
    final cantidad = _cantidadAcciones(context);
    if (cantidad <= 0) return 0;
    final cantidadPorFila = cantidad <= 5 ? cantidad : (cantidad / 2).ceil();
    final separacion = session ? 6.0 : 12.0;
    return cantidadPorFila * Medidas.alturaBotonMenor +
        (cantidadPorFila - 1) * separacion;
  }

  double _anchoNecesarioCabecera(BuildContext context) {
    final estilo = Theme.of(context).textTheme.headlineMedium;
    final pintor = TextPainter(
      text: TextSpan(text: title, style: estilo),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout(maxWidth: 900);
    final anchoAvatar = headerAvatar == null ? 0.0 : 72.0 + 14.0;
    return pintor.width + anchoAvatar;
  }

  Widget _filasAcciones(
    List<Widget> items, {
    required double spacing,
    required double runSpacing,
  }) {
    if (items.length <= 5) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            items[i],
          ],
        ],
      );
    }
    final porFila = (items.length / 2).ceil();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var inicio = 0; inicio < items.length; inicio += porFila)
          Padding(
            padding: EdgeInsets.only(top: inicio == 0 ? 0 : runSpacing),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (
                  var i = inicio;
                  i < (inicio + porFila).clamp(0, items.length);
                  i++
                ) ...[if (i > inicio) SizedBox(width: spacing), items[i]],
              ],
            ),
          ),
      ],
    );
  }

  double _alturaVolver(bool compactar) {
    if (!compactar) return backButtonHeight;
    final minimo = backButtonHeight < 64 ? backButtonHeight : 64.0;
    return (backButtonHeight * .84).clamp(minimo, backButtonHeight).toDouble();
  }

  Widget _cabecera(BuildContext context, bool estrecha) {
    final texto = _titulo(context);
    if (headerAvatar == null) return _hacerCabeceraPulsable(texto);
    if (centerHeader) {
      return _hacerCabeceraPulsable(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              headerAvatar!,
              const SizedBox(width: 14),
              Flexible(child: texto),
            ],
          ),
        ),
      );
    }
    if (estrecha) {
      return _hacerCabeceraPulsable(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [headerAvatar!, const SizedBox(height: 8), texto],
        ),
      );
    }
    return _hacerCabeceraPulsable(
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          headerAvatar!,
          const SizedBox(width: 14),
          Expanded(child: texto),
        ],
      ),
    );
  }

  Widget _hacerCabeceraPulsable(Widget contenido) {
    final onPressed = onHeaderPressed;
    if (onPressed == null) return contenido;
    return Semantics(
      button: true,
      header: true,
      label: headerActionLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: ExcludeSemantics(child: contenido),
        ),
      ),
    );
  }

  Widget _volver(
    BuildContext context,
    bool estrecha, {
    required bool alturaBaja,
    bool enabled = true,
  }) {
    final compactar = estrecha || alturaBaja;
    final flechaMinima = backButtonIconSize < 28 ? backButtonIconSize : 28.0;
    final alto = _alturaVolver(compactar);
    final tamanoFlecha = compactar
        ? (backButtonIconSize * .88)
              .clamp(flechaMinima, backButtonIconSize)
              .toDouble()
        : backButtonIconSize;
    // Los botones de la barra son solo el pictograma: el rótulo se repetía al
    // lado del dibujo y la barra se comía el ancho. El nombre sigue estando
    // para quien lo necesita ---al mantener el puntero encima y para los
    // lectores de pantalla---, que es lo que hace `IconAction`.
    return IconAction(
      icon: Icons.arrow_back,
      concept: 'volver',
      label: 'Volver',
      onPressed: enabled ? () => Navigator.maybePop(context) : null,
      size: alto,
      iconSize: tamanoFlecha,
    );
  }

  /// El título crece menos que el contenido. Quien agranda la letra lo hace
  /// para leer sus tareas, no el rótulo de la pantalla: dejarlo crecer igual
  /// se comía media pantalla antes de empezar.
  static const _maximoDelTitulo = 1.3;

  Widget _titulo(BuildContext context) {
    final contenido = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // El título y el subtítulo se recortan con puntos suspensivos en vez
        // de desbordar: el nombre del aula es tan largo como quiera el centro
        // y, sin esto, se metía por debajo de los botones de la barra.
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                fitContentToViewport &&
                    (MediaQuery.sizeOf(context).width < Pantalla.compacta ||
                        MediaQuery.sizeOf(context).height < 500)
                ? Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(fontSize: 20)
                : Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
      ],
    );
    return EscalaTextoPerfil.limitarTextoDeControl(
      context,
      contenido,
      maxFactor: _maximoDelTitulo,
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({
    required this.child,
    required this.maxContentWidth,
    this.header,
  });

  final Widget child;
  final double maxContentWidth;

  /// Barra que viaja con el contenido cuando no cabe fija.
  final Widget? header;

  static const _margenVertical = 18.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, restricciones) {
      final relleno = EdgeInsets.symmetric(
        horizontal: restricciones.maxWidth < Pantalla.compacta ? 18 : 48,
        vertical: _margenVertical,
      );
      // Reservando la altura del hueco, el contenido queda centrado cuando
      // cabe y se desplaza solo cuando no cabe. Con la letra muy ampliada en
      // un móvil, la cabecera puede dejar un hueco mínimo: de ahí que se acote
      // a cero en vez de restar sin más.
      final alturaDisponible = restricciones.maxHeight.isFinite
          ? (restricciones.maxHeight - _margenVertical * 2).clamp(
              0.0,
              double.infinity,
            )
          : 0.0;
      final cuerpo = Padding(
        padding: relleno,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: header == null ? alturaDisponible : 0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContentWidth),
              child: child,
            ),
          ),
        ),
      );
      return SingleChildScrollView(
        child: header == null ? cuerpo : Column(children: [header!, cuerpo]),
      );
    },
  );
}

/// Banda de aviso cálida en la parte superior de la pantalla.
class AvisoBanda extends StatelessWidget {
  const AvisoBanda(this.message, {super.key, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      color: Paleta.ambarSuave,
      border: Border(
        bottom: BorderSide(
          color: Paleta.ambarTinta,
          width: Medidas.trazoGrueso,
        ),
      ),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Paleta.ambarTinta,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// Aviso de trabajo sin conexión, con el botón para reenviar los cambios.
class SyncBanner extends StatefulWidget {
  const SyncBanner({super.key});

  @override
  State<SyncBanner> createState() => _SyncBannerState();
}

class _SyncBannerState extends State<SyncBanner> {
  bool enviando = false;
  String? error;

  Future<void> sincronizar() async {
    final state = AppScope.of(context);
    setState(() {
      enviando = true;
      error = null;
    });
    try {
      await state.synchronize();
    } on Object catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendientes = AppScope.of(context).repository.pendingChanges;
    return AvisoBanda(
      error ?? 'Sin conexión · $pendientes cambios pendientes de enviar',
      action: TextButton(
        onPressed: enviando ? null : sincronizar,
        child: Text(enviando ? 'Enviando…' : 'Sincronizar'),
      ),
    );
  }
}
