-- 01. Exploración y costo
-- BigQuery cobra por datos leídos, por columna. Revisa la estimación antes de ejecutar.

-- Conteo de la carga (esperado: 2.500 / 26.573 / 12)
SELECT 'beneficiarios' AS tabla, COUNT(*) AS filas FROM raw.beneficiarios
UNION ALL SELECT 'pagos', COUNT(*) FROM raw.pagos
UNION ALL SELECT 'uf', COUNT(*) FROM raw.uf;

-- Todas las columnas: estimación 2,18 MB (con LIMIT 10 sigue igual)
SELECT * FROM raw.pagos;

-- Una sola columna: estimación 209,81 KB
SELECT estado_pago, COUNT(*) AS filas
FROM raw.pagos
GROUP BY estado_pago;

-- Problemas de formato en los archivos
SELECT periodo, COUNT(*) AS filas
FROM raw.pagos
GROUP BY periodo
ORDER BY periodo;

SELECT region, COUNT(*) AS filas
FROM raw.beneficiarios
GROUP BY region
ORDER BY region;

-- Metadata de las tablas
SELECT table_name, column_name, data_type
FROM raw.INFORMATION_SCHEMA.COLUMNS;
