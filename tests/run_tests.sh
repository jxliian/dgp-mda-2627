#!/usr/bin/env bash

# Ejecuta primero la suite general y luego la suite de seguridad, con títulos
# claros en la terminal. La fixture de cada ejecución recrea autovida_test.
set -uo pipefail

TESTS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "${TESTS_DIR}/../src/backend/proyectFastAPI" && pwd)"
INTEGRATION_DIR="${TESTS_DIR}/integration"

cd "${PROJECT_DIR}"

printf '\n========== PRUEBAS DE INTEGRIDAD Y FUNCIONALIDAD ==========\n'
uv run --with pytest pytest "${INTEGRATION_DIR}" \
  --ignore="${INTEGRATION_DIR}/test_security.py" -v --durations=20
INTEGRITY_STATUS=$?

printf '\n================== PRUEBAS DE SEGURIDAD ==================\n'
uv run --with pytest pytest "${INTEGRATION_DIR}/test_security.py" -v --durations=20
SECURITY_STATUS=$?

printf '\n========================= RESUMEN =========================\n'
if [[ "${INTEGRITY_STATUS}" -eq 0 ]]; then
  printf 'Integridad y funcionalidad: CORRECTAS\n'
else
  printf 'Integridad y funcionalidad: FALLOS (código %s)\n' "${INTEGRITY_STATUS}"
fi

if [[ "${SECURITY_STATUS}" -eq 0 ]]; then
  printf 'Seguridad: CORRECTAS\n'
else
  printf 'Seguridad: FALLOS (código %s)\n' "${SECURITY_STATUS}"
fi

if [[ "${INTEGRITY_STATUS}" -ne 0 || "${SECURITY_STATUS}" -ne 0 ]]; then
  exit 1
fi
