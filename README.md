# Laboratorio GCP: pipeline de pagos de un beneficio previsional

Pipeline de datos en **BigQuery** que recibe archivos de beneficiarios y pagos, los limpia, valida reglas de negocio, separa los errores en una cuarentena y deja un mart particionado para un tablero en **Looker Studio**.

> Los datos son sintéticos, generados con `scripts/generar_datos.py`, y traen errores a propósito. La regla del beneficio está simplificada. Laboratorio de autoestudio hecho en el sandbox gratuito de BigQuery.

## Contexto

El Seguro Social Previsional (Ley 21.735) paga desde enero de 2026 el Beneficio por Años Cotizados (BAC): 0,1 UF al mes por cada año cotizado, con un tope de 2,5 UF (25 años). Para recibirlo, las mujeres necesitan al menos 10 años cotizados y los hombres al menos 20. La regla real descuenta además una anualidad a quienes se pensionan desde agosto de 2025; aquí se omite.

El laboratorio simula tres archivos:

| Archivo | Contenido | Filas |
| --- | --- | --- |
| `beneficiarios.csv` | RUT, sexo, región, meses cotizados y fecha de pensión | 2.500 |
| `pagos.csv` | Pagos de 2026 informados por tres entidades pagadoras | 26.573 |
| `uf.csv` | Valor de la UF por mes (valores de práctica, no oficiales) | 12 |

## Arquitectura

```mermaid
flowchart LR
    A[CSV de beneficiarios, pagos y UF] --> B[raw<br/>todo como texto]
    B --> C[staging<br/>tipos, formatos y duplicados]
    C --> D[pagos_validados<br/>6 reglas de calidad]
    D -->|con motivo de rechazo| E[cuarentena]
    D -->|limpios| F[marts.fct_pagos<br/>particionado y sin RUT]
    F --> G[v_resumen_mensual]
    G --> H[Looker Studio]
```

## Estructura

```
data/       CSV de práctica
scripts/    generador de los datos sintéticos (Python)
sql/        consultas en el orden en que se ejecutan
  00_esquemas_raw.txt
  01_exploracion.sql
  02_staging.sql
  03_calidad.sql
  04_marts.sql
  05_seguridad.sql
```

## Resultados

| Etapa | Resultado |
| --- | --- |
| Staging | 26.393 pagos; se eliminaron 180 duplicados exactos |
| Calidad | 26.188 pagos válidos y 205 en cuarentena |
| Cuarentena | 45 dobles pagos, 40 sin beneficiario, 35 con monto fuera de regla, 30 con monto inválido, 30 a personas no elegibles y 25 con fecha o período inválido |
| Hallazgo | PAGADOR_2 concentra 23 de los 40 pagos sin beneficiario |
| Mart | 56.086,7 UF pagadas en 2026 |
| Costo por columnas | `SELECT *` estimaba 2,18 MB; una sola columna, 209,81 KB |
| Costo por partición | Consultar solo diciembre leyó 72,52 KB en vez de 615,99 KB (88% menos) |

## Decisiones de diseño

- **Raw todo como texto.** Una fecha mal escrita no hace fallar la carga; los tipos se resuelven en staging con `SAFE_CAST` y `SAFE.PARSE_DATE`.
- **Montos en `NUMERIC`.** Con `FLOAT64`, 23 × 0,1 da 2,3000000000000003 y las comparaciones con la regla fallan.
- **Cuarentena en vez de borrar.** Cada pago queda limpio o con un motivo, para poder informarlo a la entidad pagadora y no perder trazabilidad.
- **Unicidad antes de cruzar.** Se revisa que el RUT sea único en beneficiarios para que el cruce no duplique pagos.
- **Partición por rango de enteros.** En el sandbox las particiones por fecha vencen 60 días después de su fecha y las más antiguas se borran al cargarlas, así que se particiona por `periodo_num`. Con facturación se usaría `PARTITION BY DATE_TRUNC(periodo, MONTH)`.
- **El RUT no llega a marts.** El mart usa `id_beneficiario` y la dimensión de beneficiarios un hash; en producción, con sal secreta o tokenización.
- **Tablero sobre una vista de resumen.** Looker Studio consulta BigQuery cada vez que se abre o se filtra, así que conviene no conectarlo a la tabla de detalle.

## Cómo reproducirlo

1. Activa el sandbox de BigQuery (no pide tarjeta) y crea los datasets `raw`, `staging` y `marts` en la misma ubicación.
2. Sube los tres CSV de `data/` a `raw` con los esquemas de `sql/00_esquemas_raw.txt`, omitiendo una fila de encabezado.
3. Ejecuta los archivos de `sql/` en orden. Cada uno indica los resultados esperados.
4. Conecta Looker Studio a `marts.v_resumen_mensual`.

## Cómo sería en producción

| En el laboratorio | En producción |
| --- | --- |
| CSV subidos desde la consola | Cada entidad deja su archivo en un bucket de Cloud Storage |
| Consultas ejecutadas a mano | Cloud Composer (Airflow) o Workflows detecta el archivo, carga a raw y ejecuta las transformaciones |
| `CREATE TABLE` en la consola | Modelos en Dataform versionados en Git, con aserciones de calidad |
| Revisión manual de errores | Alertas con Cloud Monitoring y Logging |
| Cuenta personal | Cuentas de servicio con permisos mínimos y secretos en Secret Manager |
