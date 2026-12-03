# Andes Market en Amazon EKS (S09 · AP7)

**Alumno:** Cristhian Omar Yaranga Julian · **Clúster:** `andes-eks-yaranga` · **Entorno:** AWS Academy Learner Lab (us-east-1)

Aplicación de 3 capas (frontend Nginx, API Node.js y SQL Server) desplegada en Amazon EKS
con Terraform, expuesta con un ALB, con escalado automático (HPA) y un pipeline de GitHub Actions (AWS Academy Learner Lab).

> 🎥 **Video:** _no incluido_
> 📄 **Informe:** [`docs/informe.pdf`](docs/)

```
andes-eks-<apellido>/
├── infra/                 # Terraform: VPC, EKS (LabRole), node group, ECR, (RDS opcional)
├── apps/
│   ├── api/               # Node.js + Express + pg  (GET/POST /api/products) + Dockerfile
│   └── frontend/          # HTML/JS estático en nginx-unprivileged + Dockerfile
├── k8s/
│   ├── base/              # Namespace, ConfigMap, Deployment/Service/HPA/PDB api, frontend
│   ├── db-sqlserver/      # SQL Server: StatefulSet + Service headless + PVC 5Gi (EBS gp3)
│   ├── db-init/           # Job + init.sql: base andes, login andes_app y tabla
│   ├── ingress-alb/       # Ingress ALB (/ -> frontend, /api -> api)
│   ├── ingress-local/     # Ingress nginx para kind
│   └── overlays/{aws,aws-rds,local}
├── .github/workflows/     # api-cicd.yml
├── load-test/             # k6 (y alternativa con hey)
├── scripts/               # secretos, addons, build/push, curl-loop, destroy
├── local/                 # kind-config.yaml
└── docs/                  # informe PDF y diagrama
```

---

## Cómo se desplegó realmente (Learner Lab)

- **VPC y clúster EKS:** creados desde la consola de AWS (asistente *VPC and more* y *Create cluster*) con la misma configuración que describe `infra/` en Terraform: VPC `10.0.0.0/16`, 2 subredes públicas y 2 privadas en us-east-1a/1b, 1 NAT Gateway, clúster 1.36 y node group `nodos-andes` (2 × c7i-flex.large) con `LabRole`.
- **Administración del clúster:** desde AWS CloudShell (Helm estaba bloqueado en Windows por Control inteligente de aplicaciones).
- **Complementos:** metrics-server (add-on de EKS), AWS Load Balancer Controller (Helm), EBS CSI driver y Amazon CloudWatch Observability (add-ons de EKS).
- **IMDS:** al no poder usar IRSA, los complementos usan `LabRole` del nodo; fue necesario `--http-put-response-hop-limit 2` en los nodos.
- **ECR:** repositorios `andes-api` y `andes-frontend` creados con `aws ecr create-repository ... scanOnPush=true`.
- **Aplicación:** `kubectl apply -k k8s/overlays/aws`.

---

## Base de datos: SQL Server

| | Opción A (obligatoria): StatefulSet | Opción B (bonificación +1): Amazon RDS |
|---|---|---|
| Motor | SQL Server 2022 **Express** (`mcr.microsoft.com/mssql/server:2022-latest`) | RDS for SQL Server Express (`db.t3.micro`) |
| Dónde corre | Pod `mssql-0` en un nodo privado (usuario no root 10001) | Subredes privadas, SG solo desde los nodos |
| Almacenamiento | PVC `data-mssql-0` → **EBS gp3 5 Gi** montado en `/var/opt/mssql` | 20 GB gp3 gestionados por RDS |
| DNS que usa la API | `mssql` (Service headless), puerto 1433 | Endpoint de RDS |
| Credenciales | Secret `db-credentials` con contraseñas aleatorias (`scripts/create-db-secret.sh`) | Usuario maestro en **Secrets Manager** (`scripts/rds-secret.sh`) |
| Overlay | `k8s/overlays/aws` | `k8s/overlays/aws-rds` |

**Inicialización:** el Job `mssql-init` (ConfigMap `mssql-init` con `init.sql`) espera a que SQL Server responda y,
con el usuario administrador (`sa` o el maestro de RDS), crea de forma idempotente la base `andes`,
el login `andes_app` con solo `db_datareader` + `db_datawriter` y la tabla:

```sql
CREATE TABLE dbo.products (
  id         INT IDENTITY(1,1) PRIMARY KEY,
  name       NVARCHAR(120) NOT NULL,
  price      DECIMAL(10,2) NOT NULL CHECK (price >= 0),
  stock      INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
  created_at DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME()
);
```

La API se conecta con `andes_app` (nunca con `sa`), usa consultas parametrizadas y, si la tabla está vacía, inserta 3 productos.
Configuración: `ConfigMap api-config` → `DB_HOST, DB_PORT, DB_NAME, DB_ENCRYPT, DB_TRUST_CERT` · `Secret db-credentials` → `DB_USER, DB_PASSWORD`.

> ⚠️ SQL Server necesita 2 GB de RAM: usa nodos **c7i-flex.large** (4 GiB). `t3.small` (2 GiB) no alcanza.

---

## 0. Requisitos y control de costos

AWS CLI v2, Terraform ≥ 1.6, kubectl, Helm 3, Docker, k6 (o hey), kind.

```bash
aws configure                      # usuario IAM de tu cuenta nueva, región us-east-1
aws sts get-caller-identity
# Presupuesto con alerta a 10 USD (hazlo UNA vez)
aws budgets create-budget --account-id $(aws sts get-caller-identity --query Account --output text) \
  --budget '{"BudgetName":"AP7","BudgetLimit":{"Amount":"10","Unit":"USD"},"TimeUnit":"MONTHLY","BudgetType":"COST"}' \
  --notifications-with-subscribers '[{"Notification":{"NotificationType":"ACTUAL","ComparisonOperator":"GREATER_THAN","Threshold":80},"Subscribers":[{"SubscriptionType":"EMAIL","Address":"TU_CORREO"}]}]'
```

⚠️ **Destruye todo al terminar cada día:** `./scripts/destroy.sh`

---

## Práctica local con kind (gratis)

```bash
# Docker Desktop: asigna al menos 6 GB de RAM (SQL Server pide 2 GB)
kind create cluster --name andes --config local/kind-config.yaml
kubectl apply -f https://kind.sigs.k8s.io/examples/ingress/deploy-ingress-nginx.yaml
kubectl wait -n ingress-nginx --for=condition=ready pod -l app.kubernetes.io/component=controller --timeout=180s

docker build --build-arg APP_VERSION=1.0.0 -t andes-api:v1.0.0 apps/api
docker build --build-arg APP_VERSION=1.0.0 -t andes-frontend:v1.0.0 apps/frontend
kind load docker-image andes-api:v1.0.0 andes-frontend:v1.0.0 --name andes

./scripts/create-db-secret.sh
kubectl apply -k k8s/overlays/local
kubectl -n andes-prod get pods -w
# Abre http://localhost:8080  y  http://localhost:8080/api/products
# Si ingress-nginx no levanta: kubectl -n andes-prod port-forward svc/api 3000:80  y prueba con curl

# metrics-server en kind (para probar el HPA)
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system --set args={--kubelet-insecure-tls}

kind delete cluster --name andes
```

---

## Fase 1 y 2 · Red y clúster EKS con Terraform

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # edita alumno, apellido, github_repo
aws eks describe-cluster-versions --default-only --query 'clusterVersions[].clusterVersion'  # versión vigente
terraform init
terraform plan -out tfplan        # ← evidencia Fase 1
terraform apply tfplan            # ~15-20 min
$(terraform output -raw kubeconfig_command)
kubectl get nodes -o wide         # ← evidencia Fase 2 (2 nodos Ready)
cd ..
```

**Learner Lab:** el clúster y los nodos usan el rol pre-creado `LabRole` (no se pueden crear roles ni OIDC).

Qué crea: VPC `10.0.0.0/16` en 2 AZ, 2 subredes públicas (`kubernetes.io/role/elb=1`) y 2 privadas
(`kubernetes.io/role/internal-elb=1`), IGW, **un** NAT Gateway, el clúster `andes-eks-<apellido>`, un managed node group
(mín. 1, deseado 2, máx. 3) en las subredes privadas, los addons `vpc-cni`, `coredns`, `kube-proxy`,
`aws-ebs-csi-driver` y `amazon-cloudwatch-observability`, y 2 repositorios ECR con escaneo al subir. Todo lleva las etiquetas `Proyecto=AP7` y `Alumno=…`.

## Fase 3 · Complementos

```bash
./scripts/install-addons.sh       # metrics-server + AWS Load Balancer Controller
kubectl get pods -n kube-system   # ← evidencia
kubectl top nodes                 # ← evidencia (espera ~1 min tras instalar metrics-server)
kubectl get sc                    # gp3 aparece al aplicar el overlay en la Fase 5
```

## Fase 4 · Imágenes en ECR

```bash
./scripts/build-push.sh api v1.0.0
./scripts/build-push.sh frontend v1.0.0
aws ecr describe-images --repository-name andes-api --query 'imageDetails[].imageTags'
```

## Fase 5 · Despliegue de la aplicación

```bash
./scripts/set-account.sh          # pone tu ID de cuenta en los overlays (una vez)
./scripts/create-db-secret.sh     # Secret con contraseñas aleatorias (no va a Git)
kubectl apply -k k8s/overlays/aws
kubectl -n andes-prod rollout status statefulset/mssql --timeout=300s   # 1-3 min la primera vez (descarga ~1.5 GB)
kubectl -n andes-prod wait --for=condition=complete job/mssql-init --timeout=300s
kubectl -n andes-prod logs job/mssql-init                              # "Inicialización de andes completada"
kubectl -n andes-prod rollout status deploy/api
kubectl get all,pvc -n andes-prod # ← evidencia

# Crear y listar productos (demuestra que llega a SQL Server)
kubectl -n andes-prod port-forward svc/api 3000:80 &
curl -s -XPOST localhost:3000/api/products -H 'content-type: application/json' -d '{"name":"Maca andina","price":15.5,"stock":30}'
curl -s localhost:3000/api/products
kubectl -n andes-prod exec -it mssql-0 -- bash -c '/opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -d andes -Q "SELECT TOP 5 * FROM dbo.products ORDER BY id DESC"'
```

**Bonificación RDS** (en vez del StatefulSet): `enable_rds = true` en `terraform.tfvars` → `terraform apply` →
`./scripts/rds-secret.sh` → `kubectl apply -k k8s/overlays/aws-rds`.

## Fase 6 · Ingress con ALB

```bash
kubectl -n andes-prod get ingress andes -w    # espera la columna ADDRESS (~2-3 min)
export ALB=http://$(kubectl -n andes-prod get ingress andes -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl -s $ALB/api/products | head -c 300; echo
kubectl -n andes-prod describe ingress andes  # ← evidencia
# Abre $ALB en el navegador
```

## Fase 7 · HPA y prueba de carga

```bash
# Terminal 1
kubectl -n andes-prod get hpa api -w
# Terminal 2
kubectl -n andes-prod get pods -l app=api -w
# Terminal 3 (≥ 3 min de carga sostenida)
k6 run -e BASE_URL=$ALB load-test/k6-api.js     # o: ./load-test/hey.sh $ALB
```
Las réplicas suben hasta 6 con CPU > 60 % y bajan a 2 aproximadamente 1-2 min después de terminar la carga
(`behavior.scaleDown.stabilizationWindowSeconds: 60`).
Si el clúster no tiene espacio para 6 pods, algunos quedan `Pending`: es la señal que usaría un Cluster Autoscaler/Karpenter (bonificación).

## Fase 8 · Actualización sin cortes y rollback

```bash
# v1.1.0: el campo "version" de la respuesta cambia de 1.0.0 a 1.1.0
./scripts/build-push.sh api v1.1.0
./scripts/curl-loop.sh $ALB/api/products          # Terminal 1 (Ctrl+C al final muestra OK/ERRORES)
REG=$(terraform -chdir=infra output -raw ecr_registry)
kubectl -n andes-prod set image deploy/api api=$REG/andes-api:v1.1.0
kubectl -n andes-prod annotate deploy/api kubernetes.io/change-cause="v1.1.0 campo version" --overwrite
kubectl -n andes-prod rollout status deploy/api

# v1.2.0 rota (la etiqueta no existe en ECR → ErrImagePull / ImagePullBackOff)
kubectl -n andes-prod set image deploy/api api=$REG/andes-api:v1.2.0
kubectl -n andes-prod annotate deploy/api kubernetes.io/change-cause="v1.2.0 rota" --overwrite
kubectl -n andes-prod rollout status deploy/api --timeout=60s   # no termina
kubectl -n andes-prod get pods -l app=api
kubectl -n andes-prod describe pod <pod-en-error>               # Events: "...v1.2.0: not found"
kubectl -n andes-prod logs <pod-en-error>                       # sin logs: el contenedor nunca arrancó

kubectl -n andes-prod rollout undo deploy/api
kubectl -n andes-prod rollout history deploy/api               # ← evidencia
```
Gracias a `maxUnavailable: 0`, los 2 pods v1.1.0 siguen sirviendo mientras el pod v1.2.0 falla.
Para que no haya cortes con el ALB se combinan: readiness gates del LB Controller (etiqueta del namespace),
`preStop: sleep 15`, `deregistration_delay` de 20 s y apagado ordenado de la API con SIGTERM.

> Nota: si vuelves a ejecutar `kubectl apply -k k8s/overlays/aws`, la imagen regresa a la etiqueta del overlay (`v1.0.0`).
> Actualiza `newTag` en el overlay si quieres fijar otra versión.

## Fase 9 · CI/CD, observabilidad y limpieza

**GitHub Actions (AWS Academy Learner Lab).** El Learner Lab no permite crear el proveedor OIDC ni roles IAM,
así que el pipeline usa las credenciales **temporales** de la sesión del lab, guardadas como GitHub Secrets
(*Settings → Secrets and variables → Actions*): `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`
(cópialas de *AWS Details → AWS CLI* en cada sesión) y la variable `EKS_CLUSTER_NAME` = `andes-eks-<apellido>`.
Caducan en unas horas: no son llaves fijas y nunca están en el código. En una cuenta normal se usaría
`role-to-assume` con OIDC.

Cada push a `main` que toque `apps/api/**` construye la imagen con la etiqueta `v<version de package.json>-<sha>`,
la sube a ECR, hace `kubectl set image` y espera el rollout (si falla, hace `rollout undo`).
Prueba: cambia `"version"` en `apps/api/package.json`, haz commit y push.

**Logs en CloudWatch** (addon `amazon-cloudwatch-observability`):
CloudWatch → Log groups → `/aws/containerinsights/andes-eks-<apellido>/application` → filtra por `api`.
Container Insights → métricas del clúster, nodos y pods.

```bash
aws logs tail /aws/containerinsights/andes-eks-<apellido>/application --since 10m --filter-pattern '"andes-api"'
```

**Destrucción:**
```bash
./scripts/destroy.sh     # borra Ingress (ALB) y namespace (EBS) ANTES de terraform destroy y verifica huérfanos
```

---

## Seguridad

- Nodos, pods y BD en subredes privadas; solo el ALB y el NAT están en las públicas.
- Learner Lab: sin IRSA ni OIDC (no se pueden crear roles); el LB Controller y el EBS CSI usan `LabRole` vía el nodo. En una cuenta propia se usaría IRSA y OIDC. No hay llaves en el repositorio.
- Imágenes multi-stage sin root (`USER 1000` en la API y `nginx-unprivileged` con uid 101), `readOnlyRootFilesystem` y `capabilities: drop ALL`.
- `.gitignore` excluye `*.tfstate`, `*.tfvars` y Secrets. La contraseña de la BD se genera en el clúster.

## Fuentes

- Módulos Terraform: [terraform-aws-modules/vpc](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws), [terraform-aws-modules/eks](https://registry.terraform.io/modules/terraform-aws-modules/eks/aws), [terraform-aws-modules/iam](https://registry.terraform.io/modules/terraform-aws-modules/iam/aws)
- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
- [kind ingress](https://kind.sigs.k8s.io/docs/user/ingress/)
