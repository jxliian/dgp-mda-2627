import 'dart:typed_data';

import 'package:autovida/models/domain.dart';
import 'package:autovida/models/student_login_settings.dart';
import 'package:autovida/services/demo_repository.dart';

/// PNG de 1x1 transparente. Al teclado le basta con poder descodificar los
/// bytes: lo que comprueban las pruebas es la secuencia, no el dibujo.
final imagenDePrueba = Uint8List.fromList(const [
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, //
  0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, //
  0, 0, 0, 11, 73, 68, 65, 84, 120, 218, 99, 96, 0, 2, 0, 0, 5, //
  0, 1, 233, 250, 220, 216, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130, //
]);

/// Servidor de demostración con el catálogo de contraseñas gráficas activado.
///
/// El `DemoRepository` dice que no hay acceso con dibujos y devuelve un
/// catálogo vacío, porque las imágenes las sirve el backend real. El teclado
/// gráfico solo se puede probar, entonces, con un catálogo propio.
class ServidorConDibujos extends DemoRepository {
  @override
  Future<StudentLoginSettings> studentLoginSettings(
    String studentUsername,
  ) async {
    final settings = await super.studentLoginSettings(studentUsername);
    return StudentLoginSettings(
      imagePassword: true,
      visibleImages: settings.visibleImages,
      passwordLength: settings.passwordLength,
    );
  }

  /// El catálogo va del `0` al `9`, así que la imagen de la posición `i` lleva
  /// el ID `i`. La contraseña «1234» del alumnado de prueba son, por tanto,
  /// las imágenes de los IDs 1, 2, 3 y 4.
  @override
  Future<List<PasswordLoginImage>> passwordImages() async => [
    for (var id = 0; id <= 9; id++)
      PasswordLoginImage(id: id, bytes: imagenDePrueba),
  ];
}
