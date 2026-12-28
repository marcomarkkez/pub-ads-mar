# EC2 de desarrollo para los walks

Una maquina de AWS que **solo se enciende para probar**. Sustituye al Codespace (32 GB de
disco, se llenaba). Coste esperado: 1–3 USD/semana.

**Apagado:** lo apagas TU al terminar (§6). El apagado automatico a los 45 min sin conexion
es solo una **segunda capa** por si se te olvida [owner 2026-12-28].

## Como encaja todo (leer primero)

```
TU PC (Windows)                                   EC2 en AWS (Ubuntu)
┌──────────────────────────────┐                 ┌──────────────────────────────┐
│ VS Code de escritorio        │  conexion SSH   │ el codigo: ~/pub-ads-mar     │
│  (programa instalado en tu   │ ═══cifrada════> │ Docker con la pila:          │
│   PC; NO es Codespaces)      │                 │   4200 app · 4300 landing    │
│                              │  tunel de       │   8000 API · 8080 tablero    │
│ Chrome/Edge de tu PC         │  puertos        │                              │
│  http://localhost:4200  ─────┼────────────────>│ localhost:4200 de la EC2     │
└──────────────────────────────┘                 └──────────────────────────────┘
```

- **VS Code** = el programa **Visual Studio Code de escritorio** instalado en tu PC
  (https://code.visualstudio.com). No es Codespaces: Codespaces es VS Code dentro del
  navegador, corriendo en una maquina de GitHub. Aqui VS Code corre en tu PC y, con la
  extension **Remote - SSH**, abre la carpeta y la terminal **de la EC2**. Se ve y se usa igual
  que el Codespace: la terminal y los ficheros son los de la EC2.
- **El navegador** = Chrome o Edge **de tu PC**, el de siempre.
- **Por que `localhost`**: la app corre en la EC2, en el `localhost:4200` *de la EC2*. Mientras
  VS Code esta conectado, mantiene un **tunel**: lo que tu navegador pide a `localhost:4200`
  *de tu PC* viaja por la conexion SSH cifrada y llega al 4200 de la EC2. Por eso no hace falta
  abrir puertos a internet, y no existe el problema de "puerto privado/publico" del Codespace.
  VS Code muestra esos puertos en la pestana **Ports** (panel de abajo), igual que el Codespace.
  **Si cierras VS Code, el tunel se cierra** y `localhost:4200` deja de responder.

## 1. Una sola vez: region y alarma de gasto

1. Entra en https://console.aws.amazon.com.
2. **Region** — arriba a la derecha, junto a tu nombre de cuenta, hay un desplegable con un
   nombre de ciudad (p. ej. "Ohio" u "Oregon"). Elige **US East (N. Virginia) us-east-1**.
   Toda la guia asume esta region: si luego "no ves tu maquina", mira primero este desplegable.
3. **Alarma de gasto** — en la **barra de busqueda de arriba** (a la izquierda, "Search")
   escribe `Budgets` y entra en *Budgets (Billing and Cost Management)*.
   - Boton **Create budget** → *Use a template* → **Monthly cost budget**.
   - *Budgeted amount*: **5** USD · *Email recipients*: tu correo → **Create budget**.
   - AWS te escribe al llegar al 85 % y al 100 %.

## 2. Una sola vez: lanzar la maquina

1. Barra de busqueda de arriba → escribe `EC2` → entra en **EC2**.
2. **Barra lateral izquierda** → seccion *Instances* → **Instances**.
3. Boton naranja **Launch instances** (arriba a la derecha). Se abre una pagina larga con
   paneles; de arriba abajo:

| Panel | Que poner |
|---|---|
| **Name and tags** | `pubads-dev` |
| **Application and OS Images** | pestana *Quick Start* → **Ubuntu** → en el desplegable, **Ubuntu Server 24.04 LTS**; *Architecture*: **64-bit (x86)** |
| **Instance type** | desplegable → escribe `m7i-flex.large` → seleccionala (2 vCPU, 8 GiB) |
| **Key pair (login)** | enlace **Create new key pair** → *Key pair name* `pubads-dev` · *RSA* · *.pem* → **Create key pair**. Se descarga `pubads-dev.pem`: muevelo a `C:\Users\<tu usuario>\.ssh\` (crea la carpeta `.ssh` si no existe). **No se puede volver a descargar**: si lo pierdes, hay que crear otra maquina |
| **Network settings** | deja *Create security group*. Marca **Allow SSH traffic from** y, en el desplegable de su derecha (dice *Anywhere 0.0.0.0/0*), elige **My IP**: AWS detecta solo la IP publica de tu internet y solo ella podra conectarse. **Desmarca** *Allow HTTPS* y *Allow HTTP* |
| **Configure storage** | cambia `8` por **30** GiB y el tipo a **gp3** |
| **Advanced details** | despliegalo (flecha). (a) *Shutdown behavior*: **Stop** (comprueba que NO diga *Terminate*: borraria la maquina al apagarla). (b) Al final del todo, caja **User data**: pega **entero** el contenido de [`ec2/bootstrap.sh`](bootstrap.sh) |

4. A la derecha, panel *Summary* → **Launch instance**. Luego **View all instances**.

El primer arranque instala todo y construye la pila: **~20 min**. Mientras, haz §3.

**Si un dia no puedes conectar** ("Connection timed out"): tu proveedor de internet te cambio
la IP. EC2 → *Instances* → marca `pubads-dev` → pestana de abajo **Security** → enlace azul
bajo *Security groups* (`launch-wizard-…`) → **Edit inbound rules** → en la regla *SSH*,
columna *Source*, elige otra vez **My IP** → **Save rules**.

## 3. Una sola vez: VS Code en tu PC

1. Instala **Visual Studio Code** (https://code.visualstudio.com) si no lo tienes.
2. Barra lateral izquierda de VS Code → icono **Extensions** (cuatro cuadrados) → busca
   **Remote - SSH** (de Microsoft) → **Install**.
3. Permisos del `.pem` (Windows; si no, SSH lo rechaza por "demasiado abierto"). En
   **PowerShell**:
   ```
   icacls $env:USERPROFILE\.ssh\pubads-dev.pem /inheritance:r /grant:r "$($env:USERNAME):R"
   ```
4. En VS Code: `Ctrl+Shift+P` → escribe *Remote-SSH: Open SSH Configuration File* → elige
   `C:\Users\<tu usuario>\.ssh\config` → pega al final:
   ```
   Host pubads-dev
       HostName PEGA-AQUI-EL-PUBLIC-IPV4-DNS
       User ubuntu
       IdentityFile ~/.ssh/pubads-dev.pem
       LocalForward 4200 localhost:4200
       LocalForward 4300 localhost:4300
       LocalForward 8000 localhost:8000
       LocalForward 8080 localhost:8080
   ```
   El **Public IPv4 DNS** sale en EC2 → *Instances* → marca `pubads-dev` → pestana de abajo
   **Details** → campo *Public IPv4 DNS* (algo como `ec2-3-90-1-2.compute-1.amazonaws.com`;
   el icono de dos cuadraditos lo copia).

## 4. Primera conexion

1. VS Code → `Ctrl+Shift+P` → *Remote-SSH: Connect to Host* → **pubads-dev**. Se abre otra
   ventana; si pregunta la plataforma, **Linux**; si pregunta por la huella, **Continue**.
   Abajo a la izquierda aparece `SSH: pubads-dev`: ya estas dentro de la EC2.
2. Menu **File → Open Folder** → `/home/ubuntu/pub-ads-mar` → OK.
3. Menu **Terminal → New Terminal** y comprueba que el arranque termino:
   ```bash
   tail -5 /var/log/cloud-init-output.log
   ```
   exige ver `LISTO`. Si aun no, espera y repite.
4. En **Chrome/Edge de tu PC**: http://localhost:4200 → la app. Login `client1@pubads.test` / `password`.

## 5. Cada dia: encender

1. EC2 → *Instances* → marca la casilla de `pubads-dev` → boton **Instance state** (arriba)
   → **Start instance**. Espera a que *Instance state* diga **Running** (~1 min).
2. **La direccion cambia en cada encendido** (no reservamos una fija: cobraria apagada):
   copia el nuevo *Public IPv4 DNS* (pestana **Details**) y sustituyelo en `HostName` (§3.4).
3. VS Code → *Remote-SSH: Connect to Host* → **pubads-dev**, y en la terminal:
   ```bash
   git pull origin mvp-build && ./dev-up.sh
   ```
   exige `LISTO`. Tablero de diseno, en otra terminal: `cd design && python3 -m http.server 8080`
   → http://localhost:8080 en tu navegador.

## 6. Cada dia: apagar (TU, siempre)

En la terminal de VS Code:
```bash
apagar
```
Para la pila y apaga la maquina (VS Code dira que perdio la conexion: es lo esperado).
Comprueba en EC2 → *Instances* que *Instance state* dice **Stopped**.

O desde la consola: marca `pubads-dev` → **Instance state → Stop instance**.
**Nunca *Terminate instance***: borra la maquina y su disco.

Apagada solo cobra el disco (~0,55 USD/semana). Encendida, ~0,10 USD/h.

**Segunda capa:** si se te olvida, la maquina se apaga sola tras **45 min sin ninguna conexion
SSH** (VS Code cerrado). Mientras VS Code este conectado NO se apaga, aunque no hagas nada:
por eso el apagado principal es el tuyo.
```bash
journalctl -t idle-shutdown                      # cuando se apago sola y por que
sudo systemctl disable --now idle-shutdown.timer # desactivar la segunda capa (no recomendado)
```

## 7. Los walks pendientes, en orden

`python3 design/walk.py --status` (solo lectura) lista los que faltan. Orden sugerido:

1. **WALK-2** — cliente. Ibas por **W2-3**: corre otra vez la sonda de **W0** en la misma
   terminal (define `TOKEN_CLIENTE`, `ID_AJENO`, `ID_REAL`) y sigue desde W2-3.
2. **WALK-6** — proveedor.
3. **WALK-5** — pagos y staff.
4. **WALK-1** — mensajes por rol.
5. **WALK-8** — landing (lo dejaste para despues); se repite desde W0.

Cada paso trae accion, resultado esperado y su sonda (copiar y pegar en la terminal de VS
Code). Las comprobaciones `node frontend/e2e-*.mjs` ya funcionan: el arranque instalo Playwright.
