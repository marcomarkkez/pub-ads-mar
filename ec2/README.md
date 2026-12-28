# EC2 de desarrollo para los walks

Una maquina de AWS que **solo se enciende para probar** y se apaga sola. Sustituye al
Codespace (32 GB de disco, se llenaba). Coste esperado: 1–3 USD/semana (ver §4).

## 1. Una sola vez: cuenta y alarma de gasto

1. Consola de AWS, arriba a la derecha: region **us-east-1 (N. Virginia)**, la mas barata.
2. **Billing and Cost Management → Budgets → Create budget** → plantilla *Monthly cost budget*
   → importe **5 USD** → tu correo. AWS avisa al 85 % y al 100 %.

## 2. Una sola vez: lanzar la maquina

**EC2 → Launch instance**:

| Campo | Valor |
|---|---|
| Name | `pubads-dev` |
| AMI | **Ubuntu Server 24.04 LTS**, arquitectura **64-bit (x86)** |
| Instance type | **m7i-flex.large** (2 vCPU, 8 GB) |
| Key pair | *Create new key pair* → `pubads-dev`, RSA, `.pem` → se descarga; guardala en `C:\Users\<tu usuario>\.ssh\pubads-dev.pem` (Windows) o `~/.ssh/` |
| Network settings | *Allow SSH traffic from* → **My IP**. Nada mas (ni HTTP ni HTTPS: los puertos van por el tunel SSH) |
| Storage | **30 GiB gp3** |
| Advanced details → User data | pega **entero** el contenido de [`ec2/bootstrap.sh`](bootstrap.sh) |

**Launch**. El primer arranque instala todo y construye la pila: **~20 min**. Mientras, sigue con §3.

Windows: si SSH se queja de permisos del `.pem`, en PowerShell:
```
icacls $env:USERPROFILE\.ssh\pubads-dev.pem /inheritance:r /grant:r "$($env:USERNAME):R"
```

## 3. Una sola vez: VS Code con Remote-SSH

1. VS Code → extension **Remote - SSH** (Microsoft).
2. `Ctrl+Shift+P` → *Remote-SSH: Open SSH Configuration File* → anade:
   ```
   Host pubads-dev
       HostName <Public IPv4 DNS de la instancia, p. ej. ec2-3-90-1-2.compute-1.amazonaws.com>
       User ubuntu
       IdentityFile ~/.ssh/pubads-dev.pem
       LocalForward 4200 localhost:4200
       LocalForward 4300 localhost:4300
       LocalForward 8000 localhost:8000
       LocalForward 8080 localhost:8080
   ```
3. `Ctrl+Shift+P` → *Remote-SSH: Connect to Host* → `pubads-dev` → abrir carpeta `/home/ubuntu/pub-ads-mar`.
4. Comprobar que el arranque termino (en la terminal de VS Code):
   ```bash
   tail -5 /var/log/cloud-init-output.log   # exige ver LISTO de dev-up.sh
   ```

Con los `LocalForward`, la app esta en **http://localhost:4200** de tu navegador, igual
que en local: sin puertos publicos ni el NETWORK_ERROR del Codespace.

**La IP cambia en cada encendido** (no reservamos IP fija: cobraria apagada). Al encender,
copia el nuevo *Public IPv4 DNS* de la consola al `HostName`.

## 4. Cada dia

1. Consola → EC2 → `pubads-dev` → **Instance state → Start**. Actualiza `HostName` (§3).
2. Conectate con Remote-SSH y en la terminal:
   ```bash
   git pull origin mvp-build && ./dev-up.sh
   ```
   exige `LISTO`. Tablero de diseno (otra terminal): `cd design && python3 -m http.server 8080`.
3. Al terminar: `docker compose stop` y cierra VS Code. **La maquina se apaga sola a los
   45 min sin ninguna sesion SSH.** Si quieres apagarla ya: `sudo shutdown -h now`.

Coste: ~0,10 USD/h encendida + ~0,55 USD/semana de disco (siempre). 10 h/semana ≈ 1,55 USD.
Olvidada encendida sin el apagado automatico: ~17 USD/semana.

Comprobar o desactivar el apagado automatico:
```bash
systemctl list-timers idle-shutdown.timer        # cuando vuelve a mirar
journalctl -t idle-shutdown                      # cuando apago y por que
sudo systemctl disable --now idle-shutdown.timer # desactivarlo (no recomendado)
```

## 5. Los walks pendientes, en orden

`python3 design/walk.py --status` (solo lectura) lista los que faltan. Orden sugerido:

1. **WALK-2** — cliente. Ibas por **W2-3**: corre de nuevo la sonda de **W0** en la misma
   terminal (define `TOKEN_CLIENTE`, `ID_AJENO`, `ID_REAL`) y sigue desde W2-3.
2. **WALK-6** — proveedor.
3. **WALK-5** — pagos y staff.
4. **WALK-1** — mensajes por rol.
5. **WALK-8** — landing (lo dejaste para despues); se repite desde W0.

Cada paso trae su accion, lo esperado y su sonda (copiar y pegar en la terminal). Las
comprobaciones automaticas `node frontend/e2e-*.mjs` ya funcionan: Playwright lo instala
el arranque.
