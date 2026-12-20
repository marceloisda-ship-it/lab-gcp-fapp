-- 03. Calidad: cada pago queda limpio o con un motivo de rechazo. No se borra nada.

-- RUT único en beneficiarios (si se repite, el cruce duplica pagos). Esperado: 0 filas
SELECT rut_limpio, COUNT(*) AS veces
FROM staging.beneficiarios
GROUP BY rut_limpio
HAVING COUNT(*) > 1;

-- Validación de pagos: se asigna el primer motivo que se cumple, en orden
CREATE OR REPLACE TABLE staging.pagos_validados AS
WITH base AS (
  SELECT
    p.*,
    b.id_beneficiario,
    b.sexo,
    b.region,
    b.meses_cotizados,
    -- Regla simplificada: 0,1 UF por año cotizado, con tope de 2,5 UF (NUMERIC para evitar errores de redondeo)
    LEAST(DIV(b.meses_cotizados, 12) * NUMERIC '0.1', NUMERIC '2.5') AS monto_uf_regla,
    IF(
      p.estado_pago = 'PAGADO',
      ROW_NUMBER() OVER (
        PARTITION BY p.rut_limpio, p.periodo_num, p.estado_pago
        ORDER BY p.fecha_pago ASC NULLS LAST, p.id_pago
      ),
      1
    ) AS orden_pago
  FROM staging.pagos AS p
  LEFT JOIN staging.beneficiarios AS b USING (rut_limpio)
)
SELECT
  *,
  CASE
    WHEN periodo_num IS NULL OR fecha_pago IS NULL THEN 'FECHA_O_PERIODO_INVALIDO'
    WHEN monto_uf IS NULL OR monto_uf < 0 THEN 'MONTO_INVALIDO'
    WHEN id_beneficiario IS NULL THEN 'SIN_BENEFICIARIO'
    WHEN (sexo = 'F' AND meses_cotizados < 120)
      OR (sexo = 'M' AND meses_cotizados < 240) THEN 'NO_ELEGIBLE'
    WHEN monto_uf != monto_uf_regla THEN 'MONTO_FUERA_DE_REGLA'
    WHEN orden_pago > 1 THEN 'DOBLE_PAGO'
  END AS motivo_rechazo
FROM base;

-- Resultado esperado: OK 26.188, DOBLE_PAGO 45, SIN_BENEFICIARIO 40, MONTO_FUERA_DE_REGLA 35,
-- MONTO_INVALIDO 30, NO_ELEGIBLE 30, FECHA_O_PERIODO_INVALIDO 25
SELECT COALESCE(motivo_rechazo, 'OK') AS resultado, COUNT(*) AS filas
FROM staging.pagos_validados
GROUP BY resultado
ORDER BY filas DESC;

-- Cuarentena (205 pagos): se informa a la entidad pagadora
CREATE OR REPLACE VIEW staging.pagos_cuarentena AS
SELECT *
FROM staging.pagos_validados
WHERE motivo_rechazo IS NOT NULL;

-- Hallazgo: PAGADOR_2 concentra 23 de los 40 pagos sin beneficiario
SELECT entidad_pagadora, motivo_rechazo, COUNT(*) AS filas
FROM staging.pagos_cuarentena
GROUP BY entidad_pagadora, motivo_rechazo
ORDER BY entidad_pagadora, filas DESC;
