import 'domain.dart';
import 'validation.dart';

/// Configuración pública del teclado de acceso, leída antes de autenticar.
class StudentLoginSettings {
  const StudentLoginSettings({
    required this.imagePassword,
    this.visibleImages = maxPictogramasVisiblesContrasena,
    this.passwordLength = maxContrasenaAlumno,
  });

  final bool imagePassword;
  final int visibleImages;
  final int passwordLength;

  factory StudentLoginSettings.fromJson(Json json) {
    final mode = json['stud_access_img_pwd'] ?? false;
    // Los servidores anteriores no enviaban la cantidad: mostraban todas.
    final count = json.containsKey('stud_access_npwd_imgs_visible')
        ? json['stud_access_npwd_imgs_visible']
        : maxPictogramasVisiblesContrasena;
    // Servidores previos omitían la longitud y usaban cuatro símbolos.
    final length = json.containsKey('stud_pwd_len')
        ? json['stud_pwd_len']
        : maxContrasenaAlumno;
    if (mode is! bool ||
        count is! int ||
        passwordImageCountError('$count') != null ||
        length is! int ||
        !validStudentPasswordLength(length)) {
      throw const FormatException(
        'El servidor ha devuelto ajustes de acceso no válidos.',
      );
    }
    return StudentLoginSettings(
      imagePassword: mode,
      visibleImages: count,
      passwordLength: length,
    );
  }
}

/// Borrador confirmado: se guarda junto a la cantidad en una sola petición.
class StudentPasswordDraft {
  const StudentPasswordDraft({
    required this.password,
    required this.symbolCount,
  });
  final String password;
  final int symbolCount;
}
