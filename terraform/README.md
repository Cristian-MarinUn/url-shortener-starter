# terraform/

# Terraform

Todo el Terraform del proyecto debe permanecer en esta carpeta. El backend remoto usa el bucket
`tfstate-acortador-nube-2026-c1`, que debe existir antes de inicializar Terraform. Su acceso debe
permanecer privado, con acceso uniforme a nivel de bucket y prevención de acceso público habilitada.

## Recursos de la fase base

- `versions.tf` fija Terraform en la familia 1.x y el provider de Google en `6.26.0`. El backend GCS
  mantiene el state fuera del repositorio.
- `variables.tf` configura el proyecto y la región; `project_id` se proporciona al inicializar Terraform
  y no se guarda en un archivo de variables.
- `main.tf` habilita las APIs que necesitarán las fases de Artifact Registry, Cloud Build, Cloud Run,
  Secret Manager, Cloud SQL e IAM. `depends_on` evita crear recursos antes de que Terraform solicite
  habilitar esas APIs. No se deshabilitan al destruir la infraestructura.
- Artifact Registry contiene las imágenes Docker. Las cuentas de servicio de frontend y backend están
  separadas; en esta fase no reciben permisos de proyecto. Las fases de secretos y base de datos agregarán
  solo los accesos que cada servicio necesite.
- `outputs.tf` expone el URI del repositorio y los correos de las cuentas de servicio; no contiene secretos.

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
