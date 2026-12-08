# terraform/

# Terraform

Todo el Terraform del proyecto debe permanecer en esta carpeta. El backend remoto usa el bucket
`tfstate-acortador-nube-2026-c1`, que debe existir antes de inicializar Terraform. Su acceso debe
permanecer privado, con acceso uniforme a nivel de bucket y prevención de acceso público habilitada.

## Recursos de la fase base

- `versions.tf` fija Terraform en la familia 1.x y el provider de Google en `6.26.0`. El backend GCS
  mantiene el state fuera del repositorio.
- `variables.tf` configura el proyecto y la región con valores no sensibles.
- `main.tf` habilita las APIs que necesitarán las fases de Artifact Registry, Cloud Build, Cloud Run,
  Secret Manager, Cloud SQL e IAM. `depends_on` evita crear recursos antes de que Terraform solicite
  habilitar esas APIs. No se deshabilitan al destruir la infraestructura.
- Artifact Registry contiene las imágenes Docker. Las cuentas de servicio de frontend y backend están
  separadas; en esta fase no reciben permisos de proyecto. Las fases de secretos y base de datos agregarán
  solo los accesos que cada servicio necesite.
- `outputs.tf` expone el URI del repositorio y los correos de las cuentas de servicio; no contiene secretos.
- `versions.tf` fija Random Provider en `3.7.2`; sus recursos efímeros generan valores que no se guardan en el state.
- `main.tf` crea los secretos `shared-secret` y `db-password` con replicación automática. Solo `shared-secret`
  tiene una versión en esta fase. La primera versión de `db-password` se creará junto con el usuario SQL en la
  Fase 4, usando el mismo valor efímero en una sola aplicación. Esa contraseña se generará como una cadena
  alfanumérica de 48 caracteres.
- Los tres bindings `google_secret_manager_secret_iam_member` conceden `secretAccessor` únicamente sobre cada
  secreto: backend accede a ambos; frontend solo a `shared-secret`.

## Recursos de la base de datos

- Cloud SQL PostgreSQL 15 usa `db-f1-micro`, edición Enterprise, disponibilidad zonal, disco PD-SSD de 10 GB
  y sin autoescalado. El nombre de la instancia tiene un sufijo generado con `random_id`.
- La instancia tiene IP pública y exige conexiones cifradas; no configura `authorized_networks`. El backend
  se conectará por el socket Unix de Cloud SQL y recibe `roles/cloudsql.client`.
- Las operaciones automáticas de backup y PITR están deshabilitadas deliberadamente para reducir costos.
  Esta decisión es apropiada para la práctica, pero no aporta recuperación ante desastres.
- `deletion_protection` está desactivado y no hay `prevent_destroy`, permitiendo recrear o destruir el entorno
  desde Terraform.
- La base y el usuario se llaman `shortener`. Ambos usan `deletion_policy = "ABANDON"` para que Terraform no
  intente borrar objetos PostgreSQL cuando se destruya la infraestructura.
- Un único `ephemeral "random_password"` genera la contraseña de 48 caracteres alfanuméricos. El mismo valor
  alimenta `password_wo` del usuario SQL y `secret_data_wo` de la primera versión de `db-password`, controlados
  por `db_password_generation`.

## Rotación de secretos

Los valores secretos no se configuran como variables, defaults ni outputs. Los contadores son locales no
sensibles:

- Para rotar `SHARED_SECRET`, incrementa `local.shared_secret_generation` y aplica el cambio. Esto publica una
  versión nueva en Secret Manager. Cuando existan los servicios de Cloud Run, despliega nuevas revisiones para
  que ambos servicios consuman la versión nueva.
- Para rotar `DB_PASSWORD`, incrementa `local.db_password_generation`. En la Fase 4, el mismo contador debe
  alimentar `secret_data_wo_version` y `password_wo_version`; planifica y aplica la versión del secreto y el
  cambio del usuario SQL juntos. Nunca rotes uno sin el otro.

Terraform no hace transacciones atómicas entre Secret Manager y Cloud SQL. Si una rotación de DB falla a
medias, no reintentes con el mismo contador: incrementa el contador otra vez y genera un plan que incluya ambos
recursos. Una aplicación completa escribirá el mismo valor efímero nuevo en ambos; puede haber una breve
desincronización hasta que la recuperación finalice.

## Inicialización y validación

Desde PowerShell, en la raíz del repositorio:

```powershell
terraform -chdir=terraform init
terraform -chdir=terraform fmt
terraform -chdir=terraform validate
```

Inicializa credenciales de Application Default Credentials antes de `init` si Terraform aún no puede
autenticarse con Google Cloud. Para validar el backend, confirma primero que el bucket ya existe y cumple
los controles de acceso indicados arriba. No incluyas credenciales ni secretos en el repositorio ni en
archivos `.tfvars` versionados.

`terraform plan` y cualquier operación que cree o modifique recursos requieren aprobación explícita antes
de ejecutarse.
