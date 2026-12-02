import 'package:flutter/material.dart';
import '../../models/domain.dart';
import '../../models/validation.dart';
import '../theme.dart';

/// Teclado gráfico: cada selección añade al PIN el ID devuelto por el backend.
/// Este catálogo es propio del acceso y no es ARASAAC. Mantener sus bytes e
/// identificadores vinculados al contrato de autenticación; los pictogramas de
/// contenido/navegación deben resolverse por separado.
class StudentImagePasswordPad extends StatelessWidget {
  const StudentImagePasswordPad({
    super.key,
    required this.password,
    required this.images,
    required this.habilitado,
    required this.puedeEnviar,
    required this.enviando,
    required this.onSubmit,
    required this.onChange,
    this.fallo = false,
    this.recuperado = false,
    this.actionLabel = 'Iniciar sesión',
    this.busyLabel = 'Entrando…',
    this.actionIcon = Icons.login,
  });

  final TextEditingController password;
  final List<PasswordLoginImage> images;
  final bool habilitado;
  final bool puedeEnviar;
  final bool enviando;
  final bool fallo;
  final bool recuperado;
  final VoidCallback onSubmit;
  final VoidCallback onChange;
  final String actionLabel;
  final String busyLabel;
  final IconData actionIcon;

  static const _anchoMinimoTecla = 180.0;
  static const _separacion = 10.0;

  bool get _completa => password.text.length >= maxImagenesContrasena;

  void _escribir(int id) {
    if (_completa) return;
    password.text += '$id';
    onChange();
  }

  void _borrar() {
    if (password.text.isNotEmpty) {
      password.text = password.text.substring(0, password.text.length - 1);
      onChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return Column(
      children: [
        _marcador(bajo),
        SizedBox(height: bajo ? 10 : 16),
        LayoutBuilder(
          builder: (context, restricciones) {
            final columnas = _columnasQueCaben(restricciones.maxWidth);
            final ancho =
                (restricciones.maxWidth - _separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < images.length; i++)
                  SizedBox(
                    width: ancho,
                    child: _tecla(images[i], i, bajo, ancho),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: bajo ? 10 : 16),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: habilitado && !fallo && password.text.isNotEmpty
                ? _borrar
                : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, bajo ? 84 : 104),
              textStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            icon: Icon(Icons.backspace_outlined, size: bajo ? 30 : 36),
            label: const Text(
              'Borrar',
              textAlign: TextAlign.center,
            ),
          )),
          const SizedBox(width: 16),
          Expanded(child: FilledButton.icon(
            onPressed: puedeEnviar && !fallo ? onSubmit : null,
            icon: Icon(actionIcon),
            label: Text(
              enviando ? busyLabel : actionLabel,
              style: TextStyle(
                fontSize: bajo ? 22 : 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              minimumSize: Size(0, bajo ? 84 : 104),
              backgroundColor: fallo
                  ? Paleta.terracotaTinta
                  : recuperado
                  ? Paleta.bosque
                  : null,
              disabledBackgroundColor: fallo
                  ? Paleta.terracotaTinta
                  : recuperado
                  ? Paleta.bosque
                  : null,
              foregroundColor: fallo || recuperado ? Colors.white : null,
              disabledForegroundColor:
                  fallo || recuperado ? Colors.white : null,
            ),
          )),
        ]),
      ],
    );
  }

  int _columnasQueCaben(double ancho) {
    final caben = ((ancho + _separacion) / (_anchoMinimoTecla + _separacion))
        .floor();
    return caben.clamp(2, 5);
  }

  /// Casillas que muestran cuántos dibujos se han pulsado, como en el boceto.
  Widget _marcador(bool bajo) => Semantics(
    liveRegion: true,
    label: fallo
        ? 'Contraseña incorrecta. La secuencia se ha borrado.'
        : '${password.text.length} imágenes seleccionadas; máximo '
              '$maxImagenesContrasena',
    excludeSemantics: true,
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        for (var i = 0; i < maxContrasenaAlumno; i++) _casilla(i, bajo),
      ],
    ),
  );

  Widget _casilla(int index, bool bajo) {
    final id = index < password.text.length
        ? int.parse(password.text[index])
        : null;
    PasswordLoginImage? image;
    if (id != null) {
      for (final candidate in images) {
        if (candidate.id == id) {
          image = candidate;
          break;
        }
      }
    }
    final seleccionada = image;
    final casilla = Container(
      width: bajo ? 92 : 108,
      height: bajo ? 94 : 110,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: seleccionada == null ? Paleta.blanco : Paleta.bosqueSuave,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: fallo
          ? const Icon(Icons.close, size: 64, color: Paleta.terracotaTinta)
          : seleccionada == null
          ? null
          : ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                seleccionada.bytes,
                width: bajo ? 78 : 94,
                height: bajo ? 78 : 94,
                fit: BoxFit.contain,
              ),
            ),
    );
    return index >= minContrasenaAlumno && seleccionada == null && !fallo
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }

  Widget _tecla(PasswordLoginImage image, int index, bool bajo, double ancho) {
    final ladoImagen = (ancho - (bajo ? 8 : 16))
        .clamp(96.0, bajo ? 124.0 : 144.0)
        .toDouble();
    return Semantics(
      label: 'Seleccionar imagen ${index + 1}',
      button: true,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: habilitado && !fallo && !_completa
            ? () => _escribir(image.id)
            : null,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.all(bajo ? 4 : 8),
          minimumSize: Size(0, bajo ? 158 : 194),
        ),
        child: Image.memory(
          image.bytes,
          width: ladoImagen,
          height: ladoImagen,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

}

/// Teclado numérico para alumnos que usan una contraseña de cifras.
/// Las cifras se muestran en las casillas para que no queden censuradas.
class StudentNumericPasswordPad extends StatelessWidget {
  const StudentNumericPasswordPad({
    super.key,
    required this.password,
    required this.habilitado,
    required this.puedeEnviar,
    required this.enviando,
    required this.onSubmit,
    required this.onChange,
    this.fallo = false,
    this.recuperado = false,
    this.actionLabel = 'Iniciar sesión',
    this.busyLabel = 'Entrando…',
    this.actionIcon = Icons.login,
  });

  final TextEditingController password;
  final bool habilitado;
  final bool puedeEnviar;
  final bool enviando;
  final bool fallo;
  final bool recuperado;
  final VoidCallback onSubmit;
  final VoidCallback onChange;
  final String actionLabel;
  final String busyLabel;
  final IconData actionIcon;

  static const _minAnchoTecla = 88.0;
  static const _separacion = 10.0;

  bool get _completa => password.text.length >= maxContrasenaAlumno;

  void _escribir(int digito) {
    if (_completa) return;
    password.text += '$digito';
    onChange();
  }

  void _borrar() {
    if (password.text.isNotEmpty) {
      password.text = password.text.substring(0, password.text.length - 1);
      onChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bajo = MediaQuery.of(context).size.height < Pantalla.altoHolgado;
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          label: fallo
              ? 'Contraseña incorrecta. La secuencia se ha borrado.'
              : '${password.text.length} dígitos introducidos',
          excludeSemantics: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < maxContrasenaAlumno; i++) _casilla(i, bajo),
            ],
          ),
        ),
        SizedBox(height: bajo ? 8 : 12),
        LayoutBuilder(
          builder: (context, restricciones) {
            final columnas =
                ((restricciones.maxWidth + _separacion) /
                        (_minAnchoTecla + _separacion))
                    .floor()
                    .clamp(2, 5);
            final ancho =
                (restricciones.maxWidth - _separacion * (columnas - 1)) /
                columnas;
            return Wrap(
              spacing: _separacion,
              runSpacing: _separacion,
              alignment: WrapAlignment.center,
              children: [
                for (var digit = 0; digit <= 9; digit++)
                  SizedBox(
                    width: ancho,
                    child: Semantics(
                      label: 'Dígito $digit',
                      button: true,
                      excludeSemantics: true,
                      child: OutlinedButton(
                        onPressed: habilitado && !fallo && !_completa
                            ? () => _escribir(digit)
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            vertical: bajo ? 14 : 22,
                          ),
                          minimumSize: Size(0, bajo ? 158 : 194),
                          textStyle: TextStyle(
                            fontSize: bajo ? 28 : 34,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text('$digit'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        SizedBox(height: bajo ? 10 : 16),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: habilitado && !fallo && password.text.isNotEmpty
                ? _borrar
                : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, bajo ? 84 : 104),
              textStyle: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            icon: Icon(Icons.backspace_outlined, size: bajo ? 30 : 36),
            label: const Text('Borrar'),
          )),
          const SizedBox(width: 16),
          Expanded(child: FilledButton.icon(
            onPressed: puedeEnviar && !fallo ? onSubmit : null,
            icon: Icon(actionIcon),
            label: Text(
              enviando ? busyLabel : actionLabel,
              style: TextStyle(
                fontSize: bajo ? 22 : 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              minimumSize: Size(0, bajo ? 84 : 104),
              backgroundColor: fallo
                  ? Paleta.terracotaTinta
                  : recuperado
                  ? Paleta.bosque
                  : null,
              disabledBackgroundColor: fallo
                  ? Paleta.terracotaTinta
                  : recuperado
                  ? Paleta.bosque
                  : null,
              foregroundColor: fallo || recuperado ? Colors.white : null,
              disabledForegroundColor:
                  fallo || recuperado ? Colors.white : null,
            ),
          )),
        ]),
      ],
    );
  }

  Widget _casilla(int index, bool bajo) {
    final tieneDigito = index < password.text.length;
    final casilla = Container(
      width: bajo ? 92 : 108,
      height: bajo ? 94 : 110,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tieneDigito ? Paleta.bosqueSuave : Paleta.blanco,
        borderRadius: BorderRadius.circular(Medidas.radioControl),
        border: Border.all(
          color: Paleta.trazoControl,
          width: Medidas.trazoGrueso,
        ),
      ),
      child: fallo
          ? const Icon(Icons.close, size: 64, color: Paleta.terracotaTinta)
          : tieneDigito
          ? Text(
              password.text[index],
              style: TextStyle(
                color: Paleta.bosque,
                fontSize: bajo ? 42 : 48,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
    return index >= minContrasenaAlumno && !tieneDigito && !fallo
        ? Opacity(opacity: 0.38, child: casilla)
        : casilla;
  }
}
