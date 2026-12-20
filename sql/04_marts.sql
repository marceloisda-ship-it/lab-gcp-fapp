-- 04. Mart: solo pagos válidos, sin RUT, particionado por período y agrupado (clustering)
-- Nota: en el sandbox las particiones por fecha vencen 60 días después de su fecha y las más
-- antiguas se borran al cargarlas. Por eso se particiona por rango de enteros (periodo_num).
-- En un proyecto con facturación se usaría PARTITION BY DATE_TRUNC(periodo, MONTH).

CREATE OR REPLACE TABLE marts.fct_pagos
PARTITION BY RANGE_BUCKET(periodo_num, GENERATE_ARRAY(202601, 202613, 1))
CLUSTER BY region, estado_pago
AS
SELECT
  p.id_pago,
  p.periodo_num,
  DATE(DIV(p.periodo_num, 100), MOD(p.periodo_num, 100), 1) AS periodo,
  p.fecha_pago,
  p.id_beneficiario,
  p.sexo,
  p.region,
  p.estado_pago,
  p.medio_pago,
  p.entidad_pagadora,
  p.monto_uf,
  ROUND(p.monto_uf * u.valor_uf) AS monto_clp
FROM staging.pagos_validados AS p
LEFT JOIN staging.uf AS u USING (periodo_num)
WHERE p.motivo_rechazo IS NULL;

-- A: todo el año. Estimación 615,99 KB. Resultado: 56.086,7 UF
SELECT SUM(monto_uf) AS uf_pagadas
FROM marts.fct_pagos
WHERE estado_pago = 'PAGADO';

-- B: solo diciembre. Estimación 72,52 KB (88% menos). Resultado: 4.949,0 UF
SELECT SUM(monto_uf) AS uf_pagadas
FROM marts.fct_pagos
WHERE estado_pago = 'PAGADO'
  AND periodo_num = 202612;

-- Vista de resumen para Looker Studio
CREATE OR REPLACE VIEW marts.v_resumen_mensual AS
SELECT
  periodo,
  region,
  COUNTIF(estado_pago = 'PAGADO') AS pagos,
  COUNTIF(estado_pago = 'RECHAZADO') AS rechazos,
  SUM(IF(estado_pago = 'PAGADO', monto_uf, 0)) AS uf_pagadas,
  SUM(IF(estado_pago = 'PAGADO', monto_clp, 0)) AS clp_pagados
FROM marts.fct_pagos
GROUP BY periodo, region;
