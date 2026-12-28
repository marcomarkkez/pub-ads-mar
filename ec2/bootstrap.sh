#!/usr/bin/env bash
# ec2/bootstrap.sh — deja una EC2 Ubuntu 24.04 lista para los walks, sin tocarla a mano.
#
# Uso: pegar ENTERO en «Advanced details → User data» al lanzar la instancia (corre una vez,
# como root, en el primer arranque). Su salida queda en /var/log/cloud-init-output.log.
# Tambien se puede correr a mano:  sudo bash ec2/bootstrap.sh
#
# Hace: Docker + git + Node 22 + Playwright/chromium (para `node frontend/e2e-*.mjs`),
# clona mvp-build en /home/ubuntu/pub-ads-mar, instala `apagar` (apagado manual) y el
# APAGADO POR INACTIVIDAD como segunda capa, y corre
# ./dev-up.sh (el primer build tarda ~15 min). Nacio el 2026-12-28: el Codespace de 32 GB
# se llenaba y la EC2 cobra por hora, asi que apagarse sola es parte del arranque.
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive
U=ubuntu; H=/home/$U; REPO=$H/pub-ads-mar
IDLE_MIN=${IDLE_MIN:-45}   # minutos sin ninguna sesion SSH antes de apagarse

apt-get update -y
apt-get install -y ca-certificates curl git python3 unzip

# Docker (script oficial) y el usuario ubuntu en el grupo docker
command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh
usermod -aG docker $U
systemctl enable --now docker

# Node 22 + Playwright fuera del arbol de la app (e2e-env.mjs lo busca en ~/.pubads-e2e)
if ! command -v node >/dev/null; then
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi
sudo -u $U -H npm install --no-save --prefix $H/.pubads-e2e playwright
$H/.pubads-e2e/node_modules/.bin/playwright install-deps chromium
sudo -u $U -H $H/.pubads-e2e/node_modules/.bin/playwright install chromium

# 2 GB de swap: los `docker build` de Angular con 8 GB de RAM van justos
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# Apagado por inactividad: si no hay ninguna conexion SSH establecida durante IDLE_MIN
# minutos, la maquina se apaga (deja de cobrar la hora; el disco y la base se conservan).
cat > /usr/local/bin/idle-shutdown <<SH
#!/usr/bin/env bash
# Llamado cada 5 min por idle-shutdown.timer. Desactivar: sudo systemctl disable --now idle-shutdown.timer
STAMP=/var/lib/idle-shutdown.last-active
LIMIT=\$(( ${IDLE_MIN} * 60 ))
[ -f "\$STAMP" ] || date +%s > "\$STAMP"
if ss -Htn state established '( sport = :22 )' | grep -q .; then
  date +%s > "\$STAMP"; exit 0
fi
IDLE=\$(( \$(date +%s) - \$(cat "\$STAMP") ))
if [ "\$IDLE" -ge "\$LIMIT" ]; then
  logger -t idle-shutdown "sin SSH desde hace \$IDLE s: docker compose stop y apagado"
  (cd $REPO && docker compose stop) || true
  rm -f "\$STAMP"
  /sbin/shutdown -h now
fi
SH
chmod +x /usr/local/bin/idle-shutdown
cat > /etc/systemd/system/idle-shutdown.service <<'U1'
[Unit]
Description=Apaga la EC2 si no hay sesiones SSH
[Service]
Type=oneshot
ExecStart=/usr/local/bin/idle-shutdown
U1
cat > /etc/systemd/system/idle-shutdown.timer <<'U2'
[Unit]
Description=Comprueba inactividad SSH cada 5 min
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
U2
rm -f /var/lib/idle-shutdown.last-active
systemctl daemon-reload
systemctl enable --now idle-shutdown.timer

# `apagar`: el apagado MANUAL (la via principal, [owner 2026-12-28]); el temporizador de
# arriba es solo la segunda capa por si se olvida.
cat > /usr/local/bin/apagar <<SH
#!/usr/bin/env bash
echo "Parando la pila y apagando la maquina (deja de cobrar la hora)…"
(cd $REPO && docker compose stop) || true
sudo /sbin/shutdown -h now
SH
chmod +x /usr/local/bin/apagar

# El repo (publico) en la rama de trabajo, y la pila arriba
if [ ! -d $REPO/.git ]; then
  sudo -u $U -H git clone --branch mvp-build https://github.com/marcomarkkez/pub-ads-mar.git $REPO
fi
cd $REPO
sudo -u $U -H sg docker -c ./dev-up.sh || echo "dev-up.sh fallo: entra por SSH y repite ./dev-up.sh"
