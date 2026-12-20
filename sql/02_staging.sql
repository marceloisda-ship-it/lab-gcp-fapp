-- 02. Staging: tipos correctos y formatos normalizados, sin cambiar el significado

CREATE OR REPLACE TABLE staging.beneficiarios AS
SELECT
  TRIM(id_beneficiario) AS id_beneficiario,
  UPPER(REGEXP_REPLACE(rut, r'[^0-9kK]', '')) AS rut_limpio,
  CASE UPPER(TRIM(sexo))
    WHEN 'F' THEN 'F' WHEN 'FEMENINO' THEN 'F'
    WHEN 'M' THEN 'M' WHEN 'MASCULINO' THEN 'M'
  END AS sexo,
  SAFE.PARSE_DATE('%Y-%m-%d', fecha_nacimiento) AS fecha_nacimiento,
  CASE
    WHEN UPPER(TRIM(region)) IN ('RM', 'METROPOLITANA', 'REGIÓN METROPOLITANA', 'REGION METROPOLITANA') THEN 'Metropolitana'
    WHEN UPPER(TRIM(region)) IN ('VALPARAISO', 'VALPARAÍSO') THEN 'Valparaíso'
    ELSE TRIM(region)
  END AS region,
  SAFE_CAST(meses_cotizados AS INT64) AS meses_cotizados,
  SAFE.PARSE_DATE('%Y-%m-%d', fecha_pension) AS fecha_pension
FROM raw.beneficiarios;

CREATE OR REPLACE TABLE staging.uf AS
SELECT
  SAFE_CAST(REPLACE(periodo, '-', '') AS INT64) AS periodo_num,
  SAFE_CAST(valor_uf AS NUMERIC) AS valor_uf
FROM raw.uf;

CREATE OR REPLACE TABLE staging.pagos AS
SELECT
  TRIM(id_pago) AS id_pago,
  UPPER(REGEXP_REPLACE(rut_beneficiario, r'[^0-9kK]', '')) AS rut_limpio,
  CASE
    WHEN REGEXP_CONTAINS(periodo, r'^\d{4}-\d{2}$')
      THEN SAFE_CAST(REPLACE(periodo, '-', '') AS INT64)
    WHEN REGEXP_CONTAINS(periodo, r'^\d{2}-\d{4}$')
      THEN SAFE_CAST(CONCAT(SUBSTR(periodo, 4, 4), SUBSTR(periodo, 1, 2)) AS INT64)
  END AS periodo_num,
  COALESCE(
    SAFE.PARSE_DATE('%Y-%m-%d', fecha_pago),
    SAFE.PARSE_DATE('%d/%m/%Y', fecha_pago)
  ) AS fecha_pago,
  SAFE_CAST(REPLACE(monto_uf, ',', '.') AS NUMERIC) AS monto_uf,
  SAFE_CAST(monto_clp AS INT64) AS monto_clp,
  UPPER(TRIM(estado_pago)) AS estado_pago,
  TRIM(medio_pago) AS medio_pago,
  TRIM(entidad_pagadora) AS entidad_pagadora
FROM raw.pagos
WHERE TRUE
QUALIFY ROW_NUMBER() OVER (PARTITION BY id_pago ORDER BY id_pago) = 1;

-- Revisión (esperado: 2.500 beneficiarios, 16 regiones, 26.393 pagos; 180 duplicados eliminados)
SELECT
  (SELECT COUNT(*) FROM staging.beneficiarios) AS beneficiarios,
  (SELECT COUNT(DISTINCT region) FROM staging.beneficiarios) AS regiones,
  (SELECT COUNT(*) FROM staging.pagos) AS pagos;
