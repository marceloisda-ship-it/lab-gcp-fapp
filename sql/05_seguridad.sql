-- 05. Datos personales: el RUT no llega a marts
-- El hash permite cruzar con otras fuentes sin mostrar el RUT. Un hash sin sal se puede revertir
-- probando todos los RUT posibles: en producción se agrega una sal secreta (Secret Manager) o tokenización.

CREATE OR REPLACE TABLE marts.dim_beneficiarios AS
SELECT
  id_beneficiario,
  TO_HEX(SHA256(rut_limpio)) AS rut_hash,
  sexo,
  region,
  meses_cotizados,
  DATE_DIFF(CURRENT_DATE(), fecha_nacimiento, YEAR) AS edad_aprox
FROM staging.beneficiarios;

-- Permisos propuestos (IAM, por grupo y con el mínimo necesario):
--   Ingeniería de datos: BigQuery Data Editor en raw, staging y marts
--   Analistas: BigQuery Data Viewer solo en marts + BigQuery Job User en el proyecto
--   Cuenta de servicio del pipeline: BigQuery Data Editor en los tres datasets + Job User
