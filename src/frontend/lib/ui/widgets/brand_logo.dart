import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Marca gráfica común de la cabecera de acceso.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 58});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Logo de AUTOVIDA',
    image: true,
    excludeSemantics: true,
    child: SvgPicture.asset(
      'web/favicon.svg',
      width: size,
      height: size,
    ),
  );
}
