# Fuentes LaTeX de la iteración 2

Reconstrucción del código LaTeX de los tres documentos entregados en la iteración 2. Los PDF
originales (`dgp/IT2-CLIENTE-CLENCH.pdf`, `dgp/IT2-EQUIPO-CLENCH.pdf`, `mda/MDA-It2-CLENCH.pdf`) no
llevan el fuente incrustado, así que estas carpetas contienen un fuente reconstruido que compila a
un documento equivalente: mismo texto, mismas tablas, mismas imágenes y el mismo estilo visual de
CLENCH.

| Documento | Fuente | Original |
|---|---|---|
| Documentación para el cliente | `dgp/IT2-CLIENTE/IT2-CLIENTE-CLENCH.tex` | 23 páginas |
| Documento de equipo | `dgp/IT2-EQUIPO/IT2-EQUIPO-CLENCH.tex` | 105 páginas |
| Documento MDA | `mda/MDA-It2/MDA-It2-CLENCH.tex` | 56 páginas |

## Cómo se compila

Desde la carpeta de cada documento:

```bash
latexmk -pdf IT2-CLIENTE-CLENCH.tex
```

Necesita una instalación de TeX Live con `mathpazo`, `cabin`, `inconsolata`, `tcolorbox`,
`tabularx`, `longtable`, `listings`, `enumitem`, `titlesec`, `fancyhdr` y `pdfpages`.

## Estructura

Cada documento sigue la organización del resto de documentación del repositorio:

- `<documento>.tex`: documento principal, con la portada, el índice y los `\input` de las secciones.
- `estilo_clench.tex`: preámbulo con la paleta, los encabezados, las tablas y las cajas de CLENCH.
- `secciones/`: una sección por archivo.
- `images/`: imágenes extraídas de los PDF originales (capturas, diagrama E/R, tablero de Jira,
  bocetos y capturas de coordinación).
- `mda/MDA-It2/anexos/`: el documento de Google del anexo A.2, que el original incrusta tal cual.

## Diferencias conocidas respecto a los PDF originales

- **Paginación.** El texto es el mismo, pero los saltos de página no coinciden exactamente:
  22 páginas frente a 23 (cliente), 49 frente a 56 (MDA) y 111 frente a 105 (equipo).
- **Guías técnicas del documento de equipo.** Las guías incrustadas se generan a partir de los
  `.md` del repositorio en su versión del 3 de diciembre de 2026 (la fecha del PDF). La guía del
  frontend del PDF corresponde a una revisión que nunca se subió al repositorio, por lo que su
  texto difiere en algunos párrafos. La guía para lanzar el sistema sí está transcrita del PDF.
- **Opciones de órdenes.** En el PDF original los dobles guiones de las opciones aparecen como un
  guion largo (`–borrar`); aquí se escriben como `--borrar`, que es lo correcto para copiarlas a
  una terminal.
- **Textos recortados.** Donde el original recortaba el contenido de una celda («Estimación
  (puntos de hist...»), aquí la columna se ensancha para que quepa.
