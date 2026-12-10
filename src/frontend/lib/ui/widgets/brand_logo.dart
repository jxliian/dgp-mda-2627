import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Marca gráfica común de la cabecera de acceso.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 58, this.onPressed});

  final double size;
  final VoidCallback? onPressed;

  Widget _logo() => SvgPicture.asset(
    'web/favicon.svg',
    width: size,
    height: size,
  );

  @override
  Widget build(BuildContext context) {
    if (onPressed == null) {
      return Semantics(
        label: 'Logo de AUTOVIDA',
        image: true,
        excludeSemantics: true,
        child: _logo(),
      );
    }
    return IconButton(
      tooltip: 'Ir a la portada de acceso',
      onPressed: onPressed,
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: EdgeInsets.zero,
      icon: ExcludeSemantics(child: _logo()),
    );
  }
}
