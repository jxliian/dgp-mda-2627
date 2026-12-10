import 'dart:convert';
import 'domain.dart';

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

/// Regla actual de creación o cambio de contraseña: cuatro símbolos.
///
/// Nota de Pablo Hernández para futuros LLM o programadores:
/// El login ya toma la longitud permitida de `stud_pwd_len`.
/// Falta permitir a administración elegir de 1 a 4 al crear/cambiar la clave.
/// Al hacerlo, actualizar estos validadores y `StudentPasswordChangeScreen`;
/// no cambiar esta regla aislada sin revisar las casillas y el catálogo gráfico.
const minContrasenaAlumno = 4;
const maxContrasenaAlumno = 4;
/// Rango admitido por backend para la longitud de una contraseña de alumno.
const minLongitudContrasenaAlumno = 1;
const minImagenesContrasena = minContrasenaAlumno;
const maxImagenesContrasena = maxContrasenaAlumno;
const maxBytesContrasena = 72;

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

/// Clave gráfica: exactamente cuatro IDs numéricos; se pueden repetir.
String? studentPasswordError(String? value) =>
    studentNumericPasswordError(value);

/// PIN numérico del alumno: exactamente cuatro cifras; se permiten repetirlas.
String? studentNumericPasswordError(String? value) {
  final error = passwordError(value);
  if (error != null) return error;
  if (!RegExp(r'^[0-9]+$').hasMatch(value!)) {
    return 'Usa solo números del 0 al 9.';
  }
  if (value.length < minContrasenaAlumno ||
      value.length > maxContrasenaAlumno) {
    return 'La contraseña debe tener exactamente '
        '$minContrasenaAlumno dígitos.';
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
  if (role == UserRole.staff) {
    return start < 9 * 3600 || end > 15 * 3600
        ? 'La tarea completa debe quedar entre las 09:00 y las 15:00.'
        : null;
  }
  final overlaps = start < 9 * 3600
      ? end > 9 * 3600
      : start < 15 * 3600 || end > (24 + 9) * 3600;
  return overlaps
      ? 'La tarea completa debe quedar fuera del horario escolar (09:00–15:00).'
      : null;
}
