# Despliegue-web

Infraestructura web en AWS creada desde cero con **Terraform** y desplegada automáticamente con **GitHub Actions**.

El proyecto crea una red pública propia (sin usar la VPC por defecto) y uno o dos servidores web con Nginx: un entorno de **desarrollo** (siempre) y un entorno de **pruebas** que se activa o desactiva con una variable.

---

## Índice

- [Arquitectura](#arquitectura)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Módulos](#módulos)
- [Variables](#variables)
- [Outputs](#outputs)
- [CI/CD con GitHub Actions](#cicd-con-github-actions)
- [Puesta en marcha](#puesta-en-marcha)
- [Flujo de trabajo para hacer cambios](#flujo-de-trabajo-para-hacer-cambios)
- [Ejemplos de cambios habituales](#ejemplos-de-cambios-habituales)
- [Destruir la infraestructura](#destruir-la-infraestructura)
- [Problemas frecuentes](#problemas-frecuentes)
- [Seguridad](#seguridad)
- [Mejoras pendientes](#mejoras-pendientes)
- [Historial](#historial)

---

## Arquitectura

```
                         Internet
                            │
                   ┌────────┴────────┐
                   │ Internet Gateway │
                   └────────┬────────┘
┌───────────────────────────┼─────────────────────────────┐
│ VPC 10.10.0.0/16          │                             │
│                  Tabla de rutas: 0.0.0.0/0 → IGW         │
│   ┌───────────────────────┼──────────────────────────┐  │
│   │ Subred pública 10.10.1.0/24 (us-east-1a)          │  │
│   │                                                   │  │
│   │   Security Group: entrada HTTP/80, salida libre   │  │
│   │   ┌──────────────────┐   ┌──────────────────┐     │  │
│   │   │ EC2 desarrollo   │   │ EC2 pruebas      │     │  │
│   │   │ Ubuntu + Nginx   │   │ Ubuntu + Nginx   │     │  │
│   │   │ (siempre)        │   │ (crear_pruebas)  │     │  │
│   │   └──────────────────┘   └──────────────────┘     │  │
│   └───────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────┘

Estado de Terraform → bucket S3 (compartido entre local y GitHub Actions)
```

| Componente | Recursos |
|---|---|
| Red | 1 VPC `10.10.0.0/16`, 1 subred pública `10.10.1.0/24` |
| Salida a Internet | 1 Internet Gateway, 1 tabla de rutas con `0.0.0.0/0`, asociación con la subred |
| Seguridad | 1 Security Group: HTTP/80 entrante, todo el tráfico saliente, **sin SSH** |
| Cómputo | EC2 de desarrollo (obligatoria) y EC2 de pruebas (según `crear_pruebas`) |
| Servicio | Nginx instalado con `user_data`, con una página que identifica el entorno |

---

## Estructura del repositorio

```
Despliegue-web/
├── .github/
│   ├── actions/
│   │   └── terraform-setup/
│   │       └── action.yml        # Action local (composite): instala Terraform + init
│   └── workflows/
│       ├── terraform.yml         # plan en PR, apply al hacer merge en main
│       └── destroy.yml           # destroy manual con confirmación
├── modules/
│   ├── module-red/               # VPC, subred, IGW, rutas y Security Group
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── module-instance/          # Una instancia EC2 con Nginx
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── user_data.sh
├── backend.tf                    # Estado remoto en S3
├── data.tf                       # Búsqueda de la AMI de Ubuntu 22.04
├── main.tf                       # Provider, módulos, locals y outputs
├── variables.tf                  # Declaración de variables del módulo raíz
└── terraform.tfvars              # Valores de las variables
```

---

## Módulos

### `module-red`

Crea toda la red del proyecto.

| Entrada | Tipo | Descripción |
|---|---|---|
| `cidr-block-vpc` | `list(string)` | CIDR de la VPC |
| `cidr-block-subnet` | `list(string)` | CIDR de la subred pública |
| `nombres` | `list(string)` | Nombres usados en las etiquetas `Name` |
| `availability_zone` | `string` | Zona de disponibilidad de la subred |

| Salida | Descripción |
|---|---|
| `vpc-id` | ID de la VPC |
| `subnet-id` | ID de la subred pública |
| `sg-id` | ID del Security Group web |

### `module-instance`

Crea **una** instancia EC2. El módulo raíz lo llama con `for_each` para crear un servidor por entorno.

| Entrada | Tipo | Descripción |
|---|---|---|
| `ami` | `string` | AMI de la instancia |
| `instance_type` | `string` | Tipo de instancia (por ejemplo, `t3.micro`) |
| `nombre` | `string` | Nombre del entorno; se muestra en la página web |
| `subnet_id` | `string` | Subred donde se lanza |
| `security_group_id` | `string` | Security Group asociado |

| Salida | Descripción |
|---|---|
| `id` | ID de la instancia |
| `public_ip` | IP pública de la instancia |

El `user_data.sh` instala Nginx y crea una página con el nombre del entorno.

---

## Variables

Se declaran en `variables.tf` y sus valores están en `terraform.tfvars`.

| Variable | Tipo | Valor actual | Descripción |
|---|---|---|---|
| `cidr-block-vpc` | `list(string)` | `["10.10.0.0/16"]` | CIDR de la VPC |
| `cidr-block-subnet` | `list(string)` | `["10.10.1.0/24"]` | CIDR de la subred |
| `nombres` | `list(string)` | `["PRINCIPAL", "PUBLICA", "DESARROLLO"]` | Nombres para las etiquetas |
| `availability_zone` | `string` | `us-east-1a` | Zona de la subred |
| `entornos` | `map(object)` | `desarrollo`, `pruebas` | Un servidor por cada entrada del mapa |
| `crear_pruebas` | `bool` | `true` (por defecto) | `true` = desarrollo y pruebas; `false` = solo desarrollo |

### Cómo funciona `crear_pruebas`

El módulo raíz filtra el mapa de entornos antes de pasárselo al `for_each`:

```hcl
locals {
  entornos_activos = {
    for k, v in var.entornos : k => v
    if k != "pruebas" || var.crear_pruebas
  }
}

module "servidor" {
  source   = "./modules/module-instance"
  for_each = local.entornos_activos
  # ...
}
```

- Con `crear_pruebas = true`, `entornos_activos` contiene desarrollo y pruebas, y se crean 2 instancias.
- Con `crear_pruebas = false`, `entornos_activos` solo contiene desarrollo, y se crea 1 instancia.

---

## Outputs

| Output | Descripción |
|---|---|
| `ips_publicas` | Mapa con la IP pública de cada entorno creado |

Ejemplo:

```
ips_publicas = {
  "desarrollo" = "x.x.x.x"
  "pruebas"    = "y.y.y.y"
}
```

Las IP aparecen al final del log del paso **Terraform apply** en GitHub Actions. Nginx tarda uno o dos minutos en estar disponible después del `apply`.

---

## CI/CD con GitHub Actions

### Workflows

| Workflow | Cuándo se ejecuta | Qué hace |
|---|---|---|
| `terraform.yml` | Al abrir una PR hacia `main` o hacer push a ella | `init`, `validate`, `plan` |
| `terraform.yml` | Push a `main` (merge de una PR) | `init`, `validate`, `plan` y **`apply`** |
| `destroy.yml` | Solo a mano (**Actions → Terraform Destroy → Run workflow**) | `init`, `plan -destroy` y **`destroy`** |

- Un push a una rama **sin PR abierta** no lanza nada.
- Los dos workflows comparten el grupo de `concurrency` `terraform`, así que nunca se ejecutan a la vez.
- `destroy.yml` solo se ejecuta si se escribe exactamente `destroy` en el campo de confirmación.

### Actions utilizadas

| Action | Tipo | Uso |
|---|---|---|
| `actions/checkout@v7` | De terceros | Descarga el código del repositorio |
| `hashicorp/setup-terraform@v4` | De terceros | Instala Terraform (dentro de la action local) |
| `./.github/actions/terraform-setup` | **Local** (composite) | Instala Terraform y ejecuta `terraform init` |

### Action local `terraform-setup`

Agrupa los pasos comunes a los dos workflows para no repetirlos:

```yaml
- name: Descargar el código
  uses: actions/checkout@v7          # siempre antes de la action local

- name: Preparar Terraform (action local)
  uses: ./.github/actions/terraform-setup
  # with:
  #   terraform-version: "1.13.0"    # opcional, por defecto "latest"
```

| Input | Por defecto | Descripción |
|---|---|---|
| `terraform-version` | `latest` | Versión de Terraform que se instala |

Notas:
- El `checkout` debe ir **antes** de la action local, porque esta forma parte del repositorio.
- En una action composite, cada paso `run:` necesita `shell: bash`.
- Los pasos de la action heredan el `env:` del job, incluidas las credenciales de AWS.

### Secrets necesarios

Se configuran en **Settings → Secrets and variables → Actions**:

| Secret | Descripción |
|---|---|
| `AWS_ACCESS_KEY_ID` | Access key de AWS |
| `AWS_SECRET_ACCESS_KEY` | Secret key de AWS |
| `AWS_SESSION_TOKEN` | Token de sesión (necesario en AWS Academy / Learner Lab) |

> ⚠️ **AWS Academy:** las credenciales del Learner Lab caducan al terminar cada sesión. Hay que **actualizar los tres secrets** cada vez que se inicia el laboratorio; si no, los workflows fallan con `ExpiredToken`.

### Estado remoto (backend S3)

El estado se guarda en S3 para que el equipo local y GitHub Actions trabajen sobre el mismo:

```hcl
terraform {
  backend "s3" {
    bucket       = "s3-deployment-github"
    key          = "despliegue-web/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true   # bloqueo del estado sin DynamoDB (Terraform >= 1.10)
  }
}
```

El bucket se creó a mano, con el versionado activado, porque Terraform no puede crear el bucket que guarda su propio estado. Por eso **no se elimina con `terraform destroy`**.

---

## Puesta en marcha

### Requisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 o superior
- [AWS CLI](https://aws.amazon.com/cli/) con credenciales válidas
- Git y una cuenta de GitHub
- Un bucket S3 para el estado, con el nombre indicado en `backend.tf`

### Primera vez (bucket del estado)

Solo hace falta si el bucket todavía no existe. Si se cambia el nombre, hay que actualizarlo también en `backend.tf`.

```bash
aws s3api create-bucket --bucket s3-deployment-github --region us-east-1
aws s3api put-bucket-versioning --bucket s3-deployment-github --versioning-configuration Status=Enabled
```

### Comprobar en local

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
```

> El `apply` se hace desde GitHub Actions al hacer merge en `main`. **No se recomienda ejecutar `terraform apply` en local**, para que lo desplegado coincida siempre con el código de `main`.

### Ver qué pasaría sin el entorno de pruebas

```bash
terraform plan -var="crear_pruebas=false"
```

El plan debe mostrar que solo se destruye `module.servidor["pruebas"]` y que desarrollo no cambia.

---

## Flujo de trabajo para hacer cambios

Cada cambio va en una rama nueva, creada desde `main` actualizada, y entra en `main` mediante una Pull Request.

```
main ──●────────────────────●── merge → apply
        \                  /
         ●── commits ──────●   feature/mi-cambio  (PR → plan)
```

1. Actualizar `main`:
   ```bash
   git switch main
   git pull
   ```
2. Crear la rama:
   ```bash
   git switch -c feature/mi-cambio
   ```
3. Hacer los cambios y comprobarlos en local (`fmt`, `validate` y `plan`).
4. Hacer commit y subir la rama:
   ```bash
   git add .
   git commit -m "Descripción del cambio"
   git push -u origin feature/mi-cambio
   ```
5. Abrir una **PR hacia `main`**. GitHub ejecuta el `plan`, que hay que revisar en la pestaña *Actions*.
6. Si hay que corregir algo, hacer otro commit en la misma rama: la PR se actualiza y se repite el `plan`.
7. Hacer **Merge pull request**. GitHub ejecuta el `apply`.
8. Comprobar el log del `apply` y las webs.
9. Borrar la rama (botón **Delete branch** en la PR) y volver a `main` con `git pull`.

### Prefijos de rama

| Prefijo | Uso | Ejemplo |
|---|---|---|
| `feature/` | Funcionalidad nueva | `feature/entorno-produccion` |
| `fix/` | Corrección de un error | `fix/availability-zone` |
| `chore/` | Mantenimiento | `chore/actualizar-actions` |
| `docs/` | Documentación | `docs/readme` |

### Deshacer un cambio ya fusionado

Usar el botón **Revert** de la PR fusionada, que crea una PR con el cambio contrario. Al fusionarla, el `apply` deja la infraestructura como estaba. **No usar `git push --force` sobre `main`.**

---

## Ejemplos de cambios habituales

### Añadir un entorno nuevo

Basta con añadir una entrada al mapa `entornos` en `terraform.tfvars`, sin tocar los módulos:

```hcl
entornos = {
  desarrollo = { instance_type = "t3.micro", nombre = "desarrollo" }
  pruebas    = { instance_type = "t3.micro", nombre = "pruebas" }
  produccion = { instance_type = "t3.micro", nombre = "produccion" }
}
```

El `plan` debe mostrar solo la creación de los recursos de `module.servidor["produccion"]`.

### Quitar un entorno

Borrar su entrada del mapa. El `plan` mostrará la destrucción solo de los recursos de ese entorno.

### Desactivar el entorno de pruebas

Añadir en `terraform.tfvars`:

```hcl
crear_pruebas = false
```

---

## Destruir la infraestructura

Desde GitHub:

1. **Actions → Terraform Destroy → Run workflow**.
2. Elegir la rama `main` y escribir `destroy` en el campo de confirmación.
3. Comprobar en el log `Destroy complete!`.

Notas:
- El siguiente merge en `main` **volverá a crear** la infraestructura, porque el código de `main` describe lo que debe existir.
- El bucket S3 del estado no se borra; si se quiere eliminar, hay que hacerlo a mano.

---

## Problemas frecuentes

| Error | Causa | Solución |
|---|---|---|
| `ExpiredToken` / `InvalidClientTokenId` | Las credenciales del Learner Lab han caducado | Actualizar los tres secrets de AWS en GitHub (y en local) |
| `Unsupported: Your requested instance type (t3.micro) is not supported in your requested Availability Zone (us-east-1e)` | La subred se creó en una zona sin instancias `t3` | Fijar `availability_zone` (por ejemplo, `us-east-1a`) |
| `Module not installed` | Se añadió un bloque `module` o se cambió un `source` | Ejecutar `terraform init` |
| `No declaration found for "var.x"` | La variable se usa en el raíz pero solo está declarada en el módulo | Declararla también en el `variables.tf` raíz |
| `Error acquiring the state lock` | Otra ejecución de Terraform está usando el estado | Esperar a que termine; si se quedó colgada, `terraform force-unlock <ID>` |
| `Can't find 'action.yml'` | La action local se usa antes del `checkout` | Poner `actions/checkout` como primer paso |
| La web muestra "Welcome to nginx!" | El `user_data` todavía se está ejecutando | Esperar uno o dos minutos y recargar |
| No aparece el botón **Run workflow** | `destroy.yml` no está en la rama `main` | Fusionarlo en `main` mediante una PR |

---

## Seguridad

- No hay credenciales en ningún fichero `.tf` ni `.tfvars`: se usan **GitHub Secrets** en CI y el perfil de AWS CLI en local.
- El Security Group **no abre SSH**; solo permite HTTP/80 de entrada.
- No se usa la VPC por defecto.
- `terraform.tfvars` se sube al repositorio porque no contiene datos sensibles (excepción `!terraform.tfvars` en `.gitignore`).
- Los ficheros `*.tfstate` están excluidos del repositorio; el estado vive en S3 con versionado.
- Recomendado: proteger la rama `main` en **Settings → Branches** (exigir PR y bloquear el *force push*).

---

## Mejoras pendientes

- [ ] Quitar la IP elástica (`aws_eip`): no es necesaria, porque la subred ya asigna IP pública (`map_public_ip_on_launch`).
- [ ] Parametrizar la región del provider con una variable.
- [ ] Usar `string` en lugar de listas para los CIDR y los nombres.
- [ ] Añadir `tags` a la tabla de rutas y al Security Group.
- [ ] Mostrar el resultado del `plan` como comentario en la PR.
- [ ] Proteger la rama `main` con un *ruleset*.
- [ ] Limpiar las ramas ya fusionadas y decidir si se mantiene `develop`.

---

## Historial

| PR | Rama → destino | Cambio |
|---|---|---|
| 1 | `feature/terraform-infra` → `develop` | Proyecto Terraform inicial: módulos de red e instancia |
| 2 | `feature/github-actions-deploy` → `main` | Backend S3, `terraform.tfvars` y workflow `terraform.yml` |
| 3 | `feature/github-actions-deploy` → `main` | Subred fijada en `us-east-1a` (error de `t3.micro` en `us-east-1e`) |
| 4 | `feature/github-actions-deploy` → `main` | Workflow manual `destroy.yml` |
| 5 | `feature/action-local` → `main` | Action local `terraform-setup` y actualización a Node.js 24 |