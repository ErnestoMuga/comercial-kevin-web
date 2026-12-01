# Comercial Kevin en Oracle Cloud (versión 3)

```
Profesor → https://comercialkevin.duckdns.org → [VM gratuita: Caddy + Spring Boot] → [Autonomous Database gratuita]
```

Tienes dos partes. **La Parte A (base de datos) se puede hacer ya.** La Parte B es la VM donde corre la aplicación.

---

## PARTE A — Base de datos (Autonomous Database)

### A1. Conectar SQL Developer con el wallet
1. SQL Developer → **+ (nueva conexión)**.
2. **Connection Type: Cloud Wallet**.
3. **Configuration File:** el .zip del wallet que descargaste (sin descomprimir).
4. **Service:** elige el que termina en `_tp` (por ejemplo `kevindb_tp`).
5. **Username:** `ADMIN`, con la clave que pusiste al crear la base. Pulsa **Test** y luego **Connect**.

### A2. Crear los usuarios
1. Con la conexión ADMIN abre `00_crear_usuarios_adb.sql`.
2. Escribe las dos claves en las líneas `DEFINE` (12 a 30 caracteres, con mayúscula, minúscula y número; sin las palabras kevin ni admin; sin comillas ni &).
3. Ejecuta con **F5**. Debe decir "Usuarios KEVIN y KEVIN_APP creados" y mostrar los dos usuarios en estado OPEN.
4. Vuelve a escribir `CAMBIAR` en las líneas DEFINE.

### A3. Instalar el sistema
1. Crea otra conexión igual (Cloud Wallet, mismo servicio `_tp`) pero con usuario **KEVIN** y su clave.
2. Con esa conexión ejecuta con **F5**, en este orden:
   1. `01_instalar_sistema.sql` (edita antes los datos del administrador: usuario, DNI, nombres y clave)
   2. `01b_caja_reportes.sql`
   3. `01c_venta_con_caja.sql`
   4. `02_datos_demo.sql` (opcional: productos y clientes de ejemplo)
3. Si algún script da error, copia el mensaje completo. Estos scripts son los de la versión local con un ajuste de **hora de Lima** (la base en la nube trabaja en UTC), y no pude probarlos en una Autonomous Database.

> **Si un script falla a la mitad** y queda instalado a medias, no lo repitas encima. Cierra la conexión `kevin_nube`, conéctate como `ADMIN`, ejecuta `99_desinstalar_adb.sql`, vuelve a ejecutar `00_crear_usuarios_adb.sql` y empieza de nuevo desde `01_instalar_sistema.sql`.

### A4. Verificar el job de las 23:59
Con la conexión KEVIN:
```sql
SELECT job_name, enabled, repeat_interval, next_run_date FROM user_scheduler_jobs;
```
Debe aparecer `JOB_BARRIDO_CAJA`, habilitado, con `next_run_date` a las 23:59 hora de Lima (`-05:00`).

### A5. Anota estos dos datos
- El **alias** del servicio: abre `tnsnames.ora` dentro del wallet y copia el nombre que termina en `_tp` (por ejemplo `kevindb_tp`).
- La clave de `KEVIN_APP`.

---

## PARTE B — VM de la aplicación

### B1. Crear la VM
1. Consola → **Compute → Instances → Create instance**. Nombre: `kevin-app`.
2. **Image:** Canonical Ubuntu 22.04.
3. **Shape → Change shape:** pestaña **Specialty and previous generation** (o AMD) → **VM.Standard.E2.1.Micro** (*Always Free-eligible*, 1 GB de RAM). Es otra forma distinta a la ARM, así que no depende del cupo que te faltó.
4. **Networking:** red nueva y subred **pública**, con *Automatically assign public IPv4 address* activado.
5. **SSH keys:** *Generate a key pair for me* y descarga la llave privada.
6. **Create.** Anota la **IP pública**.

### B2. Abrir los puertos 80 y 443
1. En la consola: tu instancia → la subred → **Security Lists** → la lista por defecto → **Add Ingress Rules**:
   - Source CIDR `0.0.0.0/0`, protocolo TCP, **Destination Port Range `80`**. Repite con **`443`**.
2. Dentro de la VM, además hay que abrirlos en el firewall del sistema (ver B3).

### B3. Preparar la VM
Conéctate (desde PowerShell, en la carpeta de la llave): `ssh -i llave.key ubuntu@IP_PUBLICA`

```bash
# 1) Memoria de apoyo (la VM tiene solo 1 GB)
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile
sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

# 2) Java 17 y zona horaria
sudo apt update && sudo apt install -y openjdk-17-jre-headless unzip
sudo timedatectl set-timezone America/Lima

# 3) Firewall del sistema
sudo iptables -I INPUT -p tcp --dport 80 -j ACCEPT
sudo iptables -I INPUT -p tcp --dport 443 -j ACCEPT
sudo apt install -y iptables-persistent     # responde Yes
sudo netfilter-persistent save

# 4) Caddy (HTTPS automático)
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt update && sudo apt install -y caddy

# 5) Carpeta de la app
sudo mkdir -p /opt/kevin/wallet && sudo chown -R ubuntu:ubuntu /opt/kevin
```

### B4. Dominio gratuito
1. Entra a **duckdns.org**, inicia sesión y crea un subdominio, por ejemplo `comercialkevin`.
2. En el campo *current ip* escribe la IP pública de la VM y pulsa **update ip**.
3. En la VM edita Caddy: `sudo nano /etc/caddy/Caddyfile` y deja solo esto:
```
comercialkevin.duckdns.org {
    reverse_proxy 127.0.0.1:8080
}
```
4. `sudo systemctl restart caddy`. Caddy consigue solo el certificado HTTPS cuando el dominio ya apunta a la IP.

### B5. Subir el programa y el wallet
En tu PC, dentro del proyecto `comercial-kevin-web`:
```
mvn clean package -DskipTests
scp -i llave.key target/comercial-kevin-web-2.0.0.jar ubuntu@IP_PUBLICA:/opt/kevin/comercial-kevin-web.jar
scp -i llave.key Wallet_XXXX.zip ubuntu@IP_PUBLICA:/opt/kevin/wallet.zip
```
Compila en tu PC, no en la VM: la VM no tiene memoria para compilar.

En la VM:
```bash
cd /opt/kevin/wallet && unzip -o ../wallet.zip && chmod 600 *
grep -o '^[a-z0-9_]*_tp' tnsnames.ora      # muestra tu alias, por ejemplo kevindb_tp
```

### B6. Configuración y servicio
1. `nano /opt/kevin/kevin.env` (cambia los valores):
```
SPRING_PROFILES_ACTIVE=nube
DB_ALIAS=kevindb_tp
DB_WALLET=/opt/kevin/wallet
DB_USUARIO=kevin_app
DB_CLAVE=LA_CLAVE_DE_KEVIN_APP
TZ=America/Lima
```
   Luego `chmod 600 /opt/kevin/kevin.env`.

2. `sudo nano /etc/systemd/system/kevin.service`:
```
[Unit]
Description=Comercial Kevin
After=network-online.target

[Service]
User=ubuntu
EnvironmentFile=/opt/kevin/kevin.env
WorkingDirectory=/opt/kevin
ExecStart=/usr/bin/java -Xmx384m -XX:+UseSerialGC -jar /opt/kevin/comercial-kevin-web.jar
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
```
3. Arranca:
```bash
sudo systemctl daemon-reload
sudo systemctl enable --now kevin
sudo journalctl -u kevin -f        # el primer arranque tarda 1 a 2 minutos; Ctrl+C para salir
```

### B7. Que la base no se apague por inactividad
La Autonomous Database gratuita se detiene tras 7 días sin conexiones. Una tarea diaria la mantiene activa:
```bash
( crontab -l 2>/dev/null; echo '0 8 * * * curl -s -o /dev/null http://127.0.0.1:8080/login' ) | crontab -
```
Si alguna vez se apaga, enciéndela desde la consola (**Autonomous Database → More actions → Start**) y espera unos 5 minutos.

### B8. Probar y entregar
1. Abre `https://comercialkevin.duckdns.org` e inicia sesión con el administrador.
2. Prueba: abrir caja, vender, imprimir comprobante, cerrar caja.
3. Crea un usuario para el profesor y entrégale el enlace con ese usuario (no el del administrador principal).

---

## Problemas frecuentes
| Mensaje | Qué revisar |
|---|---|
| ORA-01017 | Clave o usuario incorrectos en `kevin.env`, o clave de KEVIN_APP mal escrita. |
| ORA-28000 | La cuenta se bloqueó por intentos fallidos. Desbloquear: `ALTER USER kevin_app ACCOUNT UNLOCK;` como ADMIN. |
| ORA-12506 / "Network Adapter" | Revisa que el alias de `DB_ALIAS` exista en `tnsnames.ora` y que la base esté **Available**. |
| La página no abre | Revisa B2 (reglas de red), el firewall de B3 y que el DNS apunte a la IP. |
| La VM se queda sin memoria | `free -m` debe mostrar el swap activo. No subas `-Xmx`. |
| ORA-00942 / PLS-00201 | Alguno de los scripts 01, 01b o 01c no se ejecutó completo. |

## Seguridad
- Cambia la clave del administrador al primer ingreso. La aplicación queda abierta en internet.
- Guarda `kevin.env` y el wallet solo en la VM y en tu PC; no los subas a repositorios ni los compartas por chat.
- El puerto 8080 de la aplicación solo escucha dentro de la VM; el acceso público pasa siempre por Caddy (HTTPS).
