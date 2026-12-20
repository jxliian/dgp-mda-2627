// Pautas de calidad: prioriza accesibilidad, diseño responsive para tablets, evitar scroll
// evitable, coherencia visual, reutilización de recursos y bajo hardcodeo.
// Mantén el color elegido en botones, selectores y foco; deriva tonos claros
// para estados seleccionados y conserva neutras las superficies generales.
import 'package:flutter/material.dart';
import '../models/domain.dart';

/// Identidad visual del Centro CeRA.
///
/// Neutros cálidos de lino, verde bosque sereno como color principal y acentos
/// de terracota y ámbar. Superficies planas con trazo visible: ni degradados ni
/// sombras difusas. Los textos sobre el fondo superan 7:1 de contraste y los
/// acentos se reservan para filos, insignias y foco.
class Paleta {
  const Paleta._();

  static const lino = Color(0xfffbf9f5); // Fondo general
  static const papel = Color(0xfff3efe6); // Tarjetas y superficies
  static const blanco = Color(0xffffffff); // Campos de formulario

  static const bosque = Color(0xff1b4332); // Principal — 14:1 sobre lino
  static const bosqueSuave = Color(0xffe4ede7);
  static const bosqueTinta = Color(0xff14402c);

  static const terracota = Color(0xffc25e3e); // Acento cálido
  static const terracotaSuave = Color(0xfffbece5);
  static const terracotaTinta = Color(0xff8a3a22);

  static const ambar = Color(0xffd97706); // Acento de atención
  static const ambarSuave = Color(0xfffdf1dc);
  static const ambarTinta = Color(0xff7a4b06);

  static const tinta = Color(0xff1f2a24); // Texto principal — 14:1
  static const tintaSuave = Color(0xff3f4c44); // Texto secundario — 8,6:1
  static const trazo = Color(0xffd9d2c4); // Separadores y tarjetas
  // Borde de los controles: 3,1:1 sobre blanco y papel (WCAG 1.4.11).
  static const trazoControl = Color(0xff8d8779);

  static const alertaSuave = Color(0xfffdece8);
  static const alertaTinta = Color(0xff8c2f1c); // Error — 7,4:1 sobre lino
}

/// Medidas compartidas. Ergonomía táctil para tablet y trazo definido.
///
/// El objetivo es que lo pulsable ocupe buena parte de la pantalla: el
/// alumnado trabaja en tablet y conviene que cada destino sea grande y fácil
/// de acertar, muy por encima del mínimo que exige la norma.
class Medidas {
  const Medidas._();

  static const alturaBoton = 84.0; // Acción principal
  static const alturaBotonMenor = 64.0; // Secundarias (mínimo WCAG 2.2: 24)

  /// Lado del pictograma de un botón de la barra. Sin rótulo al lado, el
  /// dibujo es lo único que se ve: a 24 dentro de un botón de 64 se quedaba
  /// pequeño y sobraba marco.
  static const dibujoDeBarra = 44.0;
  static const alturaFicha = 132.0; // Fila de una lista pulsable
  static const iconoFicha = 60.0; // Icono de una fila
  static const iconoFichaVertical = 108.0; // Icono de una tarjeta en rejilla
  static const imagenAjustes =
      220.0; // Imagen principal de las opciones propias
  static const iconoAjustesCompacto = 96.0; // Imagen en una columna estrecha
  static const avatarCabeceraAlumno = 72.0;
  static const alturaTarjetaAjustes = 360.0;
  static const avatarMarcador = 160.0;
  static const avatarCamara = 184.0;
  static const marcadoresPorPagina = 6;
  static const radioTarjeta = 18.0;
  static const radioControl = 14.0;
  static const trazo = 1.5;
  static const trazoGrueso = 2.0;
  static const anilloFoco = 3.0;
  static const filoTarjeta = 6.0; // Filo de color de las fichas
  static const anchoMaximo = 1120.0;
}

/// Puntos de corte de la interfaz, medidos sobre el ancho disponible para el
/// contenido, no sobre el de la pantalla.
///
/// El dispositivo objetivo del centro es una tablet de 10 pulgadas: 1280x800
/// apaisada y 800x1280 vertical. Antes había siete números sueltos repartidos
/// por los widgets ---460, 560, 600, 620, 720, 760--- que nadie había decidido
/// juntos y que no correspondían a ningún dispositivo real.
class Pantalla {
  const Pantalla._();

  /// Móvil. Por debajo de este ancho todo va en una sola columna y los
  /// controles se compactan.
  static const compacta = 600.0;

  /// Tablet. Caben los botones de la barra con su texto, las flechas a los
  /// lados de una lista y dos campos de formulario en la misma fila.
  static const media = 760.0;

  /// Tablet apaisada o escritorio. Caben dos columnas de contenido enteras,
  /// como la ficha con su foto al lado o las dos listas de matrícula.
  static const amplia = 1024.0;

  /// Alto a partir del cual las pantallas densas caben sin apretar nada. Una
  /// tablet apaisada de 10 pulgadas se queda justo por debajo.
  static const altoHolgado = 860.0;

  /// Ancho mínimo de una tarjeta en rejilla. Las columnas salen de dividir el
  /// espacio entre esto, no de una lista de anchos fijos.
  static const anchoDeTarjeta = 230.0;

  /// Cuánto se ha agrandado la letra respecto del tamaño de base. Un alumno
  /// con «Enorme» en sus ajustes llega a 2,0.
  static double escalaDeTexto(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) / 16;

  /// La preferencia de letra agranda el texto, pero no cambia la estructura de
  /// tarjetas ni convierte los botones de la cabecera en iconos. Solo el zoom
  /// del sistema operativo activa los diseños compactos.
  static bool letraGrande(BuildContext context) =>
      escalaDeTexto(context) / EscalaTextoPerfil.factorOf(context) >= 1.45;

  /// Ancho máximo cómodo para leer un párrafo seguido. Por encima de esto la
  /// línea se hace larga y cuesta volver al principio del renglón.
  static const anchoDeLectura = 680.0;
}

/// Recuerda cuánto de la escala tipográfica viene de los ajustes de Autovida.
/// Sirve para mantener estable la estructura y limitar solo el texto de los
/// controles, respetando el zoom que haya configurado el sistema operativo.
/// Criterio: el tamaño de letra del perfil no debe reorganizar la pantalla;
/// los breakpoints usan el zoom del sistema y el espacio disponible.
class EscalaTextoPerfil extends InheritedWidget {
  const EscalaTextoPerfil({
    super.key,
    required this.factor,
    required super.child,
  });

  final double factor;

  static double factorOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EscalaTextoPerfil>()?.factor ??
      1;

  static double escalaDeControl(
    BuildContext context, {
    double maxFactor = 1.35,
  }) {
    final factorPerfil = factorOf(context);
    final factorSistema =
        MediaQuery.textScalerOf(context).scale(1) / factorPerfil;
    final factorAplicado = factorPerfil.clamp(1.0, maxFactor).toDouble();
    return factorSistema * factorAplicado;
  }

  /// Limita el incremento propio de la aplicación sin anular el zoom del SO.
  static Widget limitarTextoDeControl(
    BuildContext context,
    Widget child, {
    double maxFactor = 1.35,
  }) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: TextScaler.linear(
          escalaDeControl(context, maxFactor: maxFactor),
        ),
      ),
      child: child,
    );
  }

  @override
  bool updateShouldNotify(EscalaTextoPerfil oldWidget) =>
      factor != oldWidget.factor;
}

Color colorDesdeHex(String value) {
  var hex = value.replaceFirst('#', '');
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  return Color(int.parse('ff$hex', radix: 16));
}

/// Elige texto blanco o tinta según cuál tenga más contraste con el fondo.
/// Se comparte entre botones y vistas previas para conservar legibilidad al
/// usar colores personalizados.
Color colorDeContraste(Color fondo) {
  double ratio(Color texto) {
    final claro = texto.computeLuminance();
    final oscuro = fondo.computeLuminance();
    return (claro + .05) / (oscuro + .05);
  }

  return ratio(Colors.white) >= ratio(Paleta.tinta)
      ? Colors.white
      : Paleta.tinta;
}

/// Colores efectivos de una sesión: los del centro o los que el alumno haya
/// personalizado en sus ajustes de accesibilidad.
class _Colores {
  _Colores(AccessSettings ajustes, {required bool alumno})
    : altoContraste = alumno && ajustes.flag('contrast') {
    fondo = altoContraste
        ? Colors.white
        : alumno
        ? colorDesdeHex(ajustes.color('main_col'))
        : Paleta.lino;
    final elegido = altoContraste
        ? Colors.black
        : alumno
        ? colorDesdeHex(ajustes.color('sec_col'))
        : Paleta.bosque;
    // El acento seleccionado se usa tal cual. El texto se escoge por contraste
    // y los fondos seleccionados se derivan en tonos suaves más abajo.
    principal = elegido;
    oscuro = fondo.computeLuminance() < .179;
  }

  final bool altoContraste;
  late final Color fondo;
  late final Color principal;
  late final bool oscuro;

  Color get texto => oscuro
      ? Colors.white
      : altoContraste
      ? Colors.black
      : Paleta.tinta;
  Color get textoSuave => oscuro
      ? Colors.white
      : altoContraste
      ? Colors.black
      : Paleta.tintaSuave;
  Color get superficie => oscuro
      ? const Color(0xff22352f)
      : altoContraste
      ? Colors.white
      : Paleta.papel;
  Color get campo => oscuro ? const Color(0xff22352f) : Paleta.blanco;

  /// Borde de superficies: tarjetas, separadores y bandas.
  Color get borde => oscuro
      ? Colors.white70
      : altoContraste
      ? Colors.black
      : Paleta.trazo;

  /// Borde de controles pulsables y campos, con contraste suficiente.
  Color get bordeControl => oscuro
      ? Colors.white70
      : altoContraste
      ? Colors.black
      : Paleta.trazoControl;
  Color get foco => principal;
  Color get sobrePrincipal => colorDeContraste(principal);

  /// Un tono asociado al acento, distinto de las superficies neutras. En
  /// tema claro se aclara hacia blanco; en tema oscuro se mezcla con negro.
  Color get contenedorAcento => altoContraste
      ? superficie
      : Color.lerp(
          principal,
          oscuro ? Colors.black : Colors.white,
          oscuro ? .72 : .88,
        )!;
}

/// Tema de la sesión. Con [personalized] se aplican los ajustes de quien ha
/// entrado; sin él, la identidad del centro tal cual.
ThemeData appTheme(AccessSettings ajustes, {bool personalized = false}) {
  final c = _Colores(ajustes, alumno: personalized);
  return ThemeData(
    useMaterial3: true,
    colorScheme: _esquema(c),
    scaffoldBackgroundColor: c.fondo,
    focusColor: c.foco,
    textTheme: _tipografia(c),
    inputDecorationTheme: _campos(c),
    filledButtonTheme: FilledButtonThemeData(style: _estiloRelleno(c)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _estiloContorno(c)),
    textButtonTheme: TextButtonThemeData(style: _estiloTexto(c)),
    iconButtonTheme: IconButtonThemeData(style: _estiloIcono(c)),
    chipTheme: _chips(c),
    cardTheme: _tarjetas(c),
    dialogTheme: _dialogos(c),
    listTileTheme: _listas(c),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStatePropertyAll(c.borde),
    ),
    dividerTheme: DividerThemeData(
      color: c.borde,
      thickness: Medidas.trazo,
      space: Medidas.trazo,
    ),
    visualDensity: VisualDensity.standard,
  );
}

ColorScheme _esquema(_Colores c) =>
    ColorScheme.fromSeed(
      seedColor: c.principal,
      brightness: c.oscuro ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: c.principal,
      onPrimary: c.sobrePrincipal,
      // En modo personalizado se conserva el contenedor tonal derivado del
      // principal elegido. Fijarlo a verde bosque deja textos e iconos verdes.
      primaryContainer: c.contenedorAcento,
      onPrimaryContainer: c.texto,
      secondary: c.foco,
      secondaryContainer: c.contenedorAcento,
      onSecondaryContainer: c.texto,
      surface: c.fondo,
      onSurface: c.texto,
      surfaceContainer: c.superficie,
      surfaceContainerHighest: c.superficie,
      onSurfaceVariant: c.textoSuave,
      outline: c.borde,
      outlineVariant: c.borde,
      error: Paleta.alertaTinta,
    );

/// Jerarquía tipográfica: frases cortas, caja mixta y espaciado generoso.
TextTheme _tipografia(_Colores c) {
  final base = ThemeData(
    brightness: c.oscuro ? Brightness.dark : Brightness.light,
  ).textTheme;
  return base
      .apply(bodyColor: c.texto, displayColor: c.texto)
      .copyWith(
        headlineLarge: base.headlineLarge?.copyWith(
          fontSize: 34,
          height: 1.15,
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
          color: c.texto,
        ),
        headlineMedium: base.headlineMedium?.copyWith(
          fontSize: 27,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: .2,
          color: c.texto,
        ),
        titleLarge: base.titleLarge?.copyWith(
          fontSize: 21,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: .15,
          color: c.texto,
        ),
        titleMedium: base.titleMedium?.copyWith(
          fontSize: 18,
          height: 1.35,
          fontWeight: FontWeight.w600,
          color: c.texto,
        ),
        bodyLarge: base.bodyLarge?.copyWith(
          fontSize: 17,
          height: 1.5,
          letterSpacing: .1,
          color: c.texto,
        ),
        bodyMedium: base.bodyMedium?.copyWith(
          fontSize: 16,
          height: 1.5,
          letterSpacing: .1,
          color: c.textoSuave,
        ),
        labelLarge: base.labelLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: .2,
        ),
      );
}

InputDecorationTheme _campos(_Colores c) {
  OutlineInputBorder borde(Color color, double ancho) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Medidas.radioControl),
    borderSide: BorderSide(color: color, width: ancho),
  );
  return InputDecorationTheme(
    filled: true,
    fillColor: c.campo,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
    labelStyle: TextStyle(fontSize: 16, color: c.textoSuave),
    helperStyle: TextStyle(fontSize: 14, color: c.textoSuave),
    helperMaxLines: 3,
    errorStyle: const TextStyle(fontSize: 15, color: Paleta.alertaTinta),
    errorMaxLines: 3,
    border: borde(c.bordeControl, Medidas.trazo),
    enabledBorder: borde(c.bordeControl, Medidas.trazo),
    focusedBorder: borde(c.foco, Medidas.anilloFoco),
    errorBorder: borde(Paleta.alertaTinta, Medidas.trazoGrueso),
    focusedErrorBorder: borde(Paleta.alertaTinta, Medidas.anilloFoco),
  );
}

/// Anillo de foco grueso y cálido, visible sobre cualquier superficie.
WidgetStateProperty<BorderSide> _ladoConFoco(
  _Colores c,
  Color base,
  double ancho,
) => WidgetStateProperty.resolveWith(
  (estados) => estados.contains(WidgetState.focused)
      ? BorderSide(color: c.foco, width: Medidas.anilloFoco)
      : BorderSide(color: base, width: ancho),
);

RoundedRectangleBorder get _formaControl => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(Medidas.radioControl),
);

ButtonStyle _estiloRelleno(_Colores c) => FilledButton.styleFrom(
  minimumSize: const Size(72, Medidas.alturaBoton),
  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
  shape: _formaControl,
).copyWith(side: _ladoConFoco(c, Colors.transparent, 0));

ButtonStyle _estiloContorno(_Colores c) => OutlinedButton.styleFrom(
  minimumSize: const Size(72, Medidas.alturaBoton),
  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
  foregroundColor: c.texto,
  backgroundColor: c.oscuro ? null : Paleta.blanco,
  shape: _formaControl,
).copyWith(side: _ladoConFoco(c, c.bordeControl, Medidas.trazoGrueso));

ButtonStyle _estiloTexto(_Colores c) => TextButton.styleFrom(
  minimumSize: const Size(64, Medidas.alturaBotonMenor),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  foregroundColor: c.oscuro ? Colors.white : c.principal,
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  shape: _formaControl,
).copyWith(side: _ladoConFoco(c, Colors.transparent, 0));

ButtonStyle _estiloIcono(_Colores c) => IconButton.styleFrom(
  minimumSize: const Size(Medidas.alturaBotonMenor, Medidas.alturaBotonMenor),
  shape: _formaControl,
).copyWith(side: _ladoConFoco(c, Colors.transparent, 0));

ChipThemeData _chips(_Colores c) => ChipThemeData(
  backgroundColor: c.oscuro ? c.superficie : Paleta.blanco,
  selectedColor: c.contenedorAcento,
  side: BorderSide(color: c.bordeControl, width: Medidas.trazo),
  labelStyle: TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: c.texto,
  ),
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
  shape: _formaControl,
  showCheckmark: true,
  checkmarkColor: c.texto,
);

CardThemeData _tarjetas(_Colores c) => CardThemeData(
  elevation: 0,
  color: c.superficie,
  margin: EdgeInsets.zero,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
    side: BorderSide(color: c.borde, width: Medidas.trazo),
  ),
);

DialogThemeData _dialogos(_Colores c) => DialogThemeData(
  backgroundColor: c.oscuro ? c.superficie : Paleta.lino,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Medidas.radioTarjeta),
    side: BorderSide(color: c.borde, width: Medidas.trazoGrueso),
  ),
  titleTextStyle: TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: c.texto,
  ),
  contentTextStyle: TextStyle(fontSize: 17, height: 1.5, color: c.texto),
);

ListTileThemeData _listas(_Colores c) => ListTileThemeData(
  minVerticalPadding: 14,
  iconColor: c.texto,
  titleTextStyle: TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: c.texto,
  ),
  subtitleTextStyle: TextStyle(fontSize: 15, color: c.textoSuave),
  shape: _formaControl,
);
