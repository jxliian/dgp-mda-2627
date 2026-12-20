// Pautas de calidad: prioriza las siguientes pautas: mantener validaciones coherentes con
// el backend, centralizar reglas, favorecer accesibilidad y reducir hardcodeo.
import 'dart:convert';
import 'domain.dart';
import 'school_schedule.dart';

String? requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'Completa este campo.' : null;
String? usernameError(String? value) {
  if (requiredText(value) != null) return 'Escribe el nombre de usuario.';
  if (value!.trim().length > 50 || RegExp(r'\s').hasMatch(value.trim())) {
    return 'Usa hasta 50 caracteres, sin espacios.';
  }
  return null;
}

String? fullNameError(String? value) {
  if (requiredText(value) != null) return 'Escribe el nombre completo.';
  if (value!.trim().length > 150 ||
      RegExp(r'\d').hasMatch(value) ||
      !RegExp(r'[a-zA-ZÀ-ž]').hasMatch(value)) {
    return 'Escribe un nombre con letras, sin números (máximo 150 caracteres).';
  }
  return null;
}

/// Reglas del backend para la contraseña del alumno (de 1 a 4 símbolos).
const minContrasenaAlumno = 1;
const maxContrasenaAlumno = 4;

/// Rango admitido por backend para la longitud de una contraseña de alumno.
const minLongitudContrasenaAlumno = minContrasenaAlumno;
const minImagenesContrasena = minContrasenaAlumno;
const maxImagenesContrasena = maxContrasenaAlumno;
const maxBytesContrasena = 72;

bool validStudentPasswordLength(int count) =>
    count >= minContrasenaAlumno && count <= maxContrasenaAlumno;

/// El catálogo de acceso usa los diez identificadores del 0 al 9.
const minPictogramasVisiblesContrasena = 1;
const maxPictogramasVisiblesContrasena = 10;

String? passwordImageCountError(String? value) {
  if (value == null || !RegExp(r'^[0-9]+$').hasMatch(value)) {
    return 'Escribe un número entero del 1 al 10.';
  }
  final count = int.tryParse(value);
  return count == null ||
          count < minPictogramasVisiblesContrasena ||
          count > maxPictogramasVisiblesContrasena
      ? 'Elige una cantidad entre 1 y 10.'
      : null;
}

/// Clave gráfica: entre 1 y 4 IDs numéricos; se pueden repetir.
String? studentPasswordError(String? value) =>
    studentNumericPasswordError(value);

/// PIN numérico del alumno: entre 1 y 4 cifras; se permiten repetirlas.
String? studentNumericPasswordError(String? value) {
  final error = passwordError(value);
  if (error != null) return error;
  if (!RegExp(r'^[0-9]+$').hasMatch(value!)) {
    return 'Usa solo números del 0 al 9.';
  }
  if (!validStudentPasswordLength(value.length)) {
    return 'La contraseña debe tener entre $minContrasenaAlumno y '
        '$maxContrasenaAlumno dígitos.';
  }
  return null;
}

/// La cantidad limita el alfabeto, no la longitud de la secuencia.
String? studentPasswordSymbolsError(String? value, int count) {
  final formatError = studentNumericPasswordError(value);
  if (formatError != null) return formatError;
  if (passwordImageCountError('$count') != null) {
    return 'Elige primero una cantidad de símbolos entre 1 y 10.';
  }
  if (value!.codeUnits.any((digit) => digit - 48 >= count)) {
    return 'Usa solo los símbolos disponibles para la cantidad elegida.';
  }
  return null;
}

/// No cambia el alfabeto de una cuenta existente sin una nueva contraseña.
String? studentCredentialChangesError(Json payload, {AppUser? previous}) {
  if ((previous?.role.name ?? payload['role']) != 'student') return null;
  final count = payload.containsKey('stud_access_npwd_imgs_visible')
      ? payload['stud_access_npwd_imgs_visible']
      : previous?.access.number('npwd_imgs_visible') ??
            maxPictogramasVisiblesContrasena;
  if (count is! int || passwordImageCountError('$count') != null) {
    return 'Elige una cantidad de símbolos entre 1 y 10.';
  }
  if (previous != null &&
      count != previous.access.number('npwd_imgs_visible') &&
      payload['password'] == null) {
    return 'Para cambiar los símbolos, crea y confirma una contraseña nueva.';
  }
  if (payload['password'] != null) {
    return payload['password'] is String
        ? studentPasswordSymbolsError(payload['password'] as String, count)
        : 'Escribe una contraseña válida.';
  }
  return null;
}

String? passwordError(String? value) {
  if (value == null || value.isEmpty) return 'Escribe la contraseña.';
  return utf8.encode(value).length > maxBytesContrasena
      ? 'La contraseña supera los $maxBytesContrasena bytes permitidos.'
      : null;
}

String? positiveInteger(String? value) =>
    int.tryParse(value ?? '') == null || int.parse(value!) <= 0
    ? 'Escribe un número entero mayor que cero.'
    : null;

String? stepDescriptionError(String? value) => requiredText(value);

/// Mirrors task_schedule.py; the server remains the authority for permissions.
String? scheduleError(UserRole role, String? hour, int duration) {
  if (duration <= 0) return 'La duración debe ser mayor que cero.';
  if (hour == null) {
    return role == UserRole.staff
        ? 'El personal debe indicar una hora de inicio.'
        : null;
  }
  final match = RegExp(
    r'^(\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?$',
  ).firstMatch(hour);
  if (match == null) return 'Escribe una hora válida.';
  final h = int.parse(match[1]!);
  final m = int.parse(match[2]!);
  final s = int.parse(match[3] ?? '0');
  if (h > 23 || m > 59 || s > 59) return 'Escribe una hora válida.';
  final start = h * 3600 + m * 60 + s;
  final end = start + duration * 60;
  final comienzoHorario = SchoolSchedule.startMinute * 60;
  final finHorario = SchoolSchedule.endMinute * 60;
  final horaInicioEscolar =
      '${SchoolSchedule.startHour.toString().padLeft(2, '0')}:00';
  final horaFinEscolar =
      '${SchoolSchedule.endHour.toString().padLeft(2, '0')}:00';
  final etiquetaHorario = '$horaInicioEscolar–$horaFinEscolar';
  if (role == UserRole.staff) {
    return start < comienzoHorario || end > finHorario
        ? 'La tarea completa debe quedar entre las $horaInicioEscolar y las $horaFinEscolar.'
        : null;
  }
  final overlaps = start < comienzoHorario
      ? end > comienzoHorario
      : start < finHorario || end > 24 * 3600 + comienzoHorario;
  if (overlaps) {
    return 'La tarea completa debe quedar fuera del horario escolar ($etiquetaHorario).';
  }
  final horaDormir = SchoolSchedule.bedtimeMinute * 60;
  if (start >= horaDormir || (start < horaDormir && end > horaDormir)) {
    return 'La tarea debe terminar antes de las '
        '${SchoolSchedule.bedtimeHour.toString().padLeft(2, '0')}:00, '
        'la hora de dormir.';
  }
  return null;
}

/// Valida antes de enviar: una petición inválida no guarda otros campos.
String? studentNoticeSettingsError(Json payload, {required bool isAdmin}) {
  const enabled = 'stud_access_notifications';
  const minutes = 'stud_access_notice_minutes';
  if (!payload.containsKey(enabled) && !payload.containsKey(minutes)) {
    return null;
  }
  if (!isAdmin) return 'Solo administración puede cambiar los avisos.';
  if (payload.containsKey(enabled) && payload[enabled] is! bool) {
    return 'El aviso debe estar activado o desactivado.';
  }
  if (payload.containsKey(minutes)) {
    final value = payload[minutes];
    if (value is! int || value < 1 || value > 30) {
      return 'Escribe un número entero entre 1 y 30 minutos.';
    }
  }
  return null;
}
