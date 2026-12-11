#!/bin/bash
# 911 is the uid the image gives its built-in bunadmin, so defaulting to it made
# every custom USER_NAME collide. README and docker-compose.yml both document 1000.
PUID=${PUID:-1000}
PGID=${PGID:-1000}
BUNUSER=${USER_NAME:-bunadmin};
FPYVENV="/app/pyvenv"
RTXT="/app/requirements.txt"
NUSER=""
RUNENGINE="bun"
PRJDIR="/app"
script="app.js"

if [ "$BUNUSER" = "bunadmin" ]; then
  groupmod -o -g "$PGID" bunadmin
  usermod -o -u "$PUID" bunadmin
elif id -u "$BUNUSER" >/dev/null 2>&1; then
  # A restarted container keeps its own /etc/passwd, so the user is already there and
  # useradd would fail. Realign the ids instead of treating it as an error.
  echo "User '$BUNUSER' already exists - reusing it"
  groupmod -o -g "$PGID" "$BUNUSER"
  usermod -o -u "$PUID" "$BUNUSER"
else
  echo "Create new user"
  if ! useradd \
      -u ${PUID} -U \
      -d /home/$BUNUSER \
      -s /bin/bash $BUNUSER; then
    echo "ERROR: cannot create user '$BUNUSER' with UID $PUID - the UID or the name is already in use." >&2
    exit 1
  fi
  echo "$BUNUSER:$USER_PASSWORD" | chpasswd
  usermod -G users $BUNUSER
  # usermod -aG sudo $BUNUSER
  mkdir -p /home/$BUNUSER
  chown -R ${PUID}:${PGID} /home/$BUNUSER \
    /build \
    /deployment
  groupmod -o -g "$PGID" $BUNUSER
  usermod -o -u "$PUID" $BUNUSER
fi

GL="NO" 
if [ ! -z ${PYVENV} ];then
  GL=$PYVENV  
fi

if [ "$GL" = "YES" ]  && [ ! -d ${FPYVENV} ]; then

    uv venv ${FPYVENV} && source ${FPYVENV}/bin/activate
    if [[ -f ${RTXT} ]]; then      
      uv pip install -r ${RTXT}
    fi
    if [ ! -z ${USER_NAME+x} ]; then
      chown -R ${PUID}:${PGID} ${FPYVENV}
    fi
    echo "Python virtual environment setup done!"
fi

PJSON="/app/package.json"
NMODULES="/app/node_modules"

# Flags chosen to match the previous `bun install --linker hoisted --no-save --no-lockfile`:
#   --node-linker=hoisted  the same flattened layout bun produced, verified identical
#   --no-lockfile          keep pnpm-lock.yaml out of the mounted project
# `--no-save` has no counterpart: pnpm never rewrites package.json during install.
# The build-script policy is deliberately left at pnpm's default, which is what bun
# did too - the project's own lifecycle scripts run, dependency scripts are blocked.
pnpm_install() {
  local log rc
  log=$(cd /app && pnpm install --node-linker=hoisted --no-lockfile 2>&1)
  rc=$?
  [ -n "$log" ] && printf '%s\n' "$log"
  # pnpm exits non-zero when it blocks a dependency build script. The packages are
  # on disk regardless, so this is a policy report rather than a failed install -
  # it must not stop the chown that follows, and it needs an explanation.
  if [ $rc -ne 0 ] && printf '%s' "$log" | grep -q "Ignored build scripts"; then
    echo "NOTE: pnpm blocked the build scripts listed above; the packages are installed."
    echo "      List them under allowBuilds in pnpm-workspace.yaml to let them run."
  fi
  return 0
}

# An unset SYNO expanded to an empty command, which bash treats as success, so the
# Synology branch ran by default. Normalise it before testing.
SYNO_ON="no"
case "${SYNO:-}" in
  true|TRUE|True|yes|YES|1) SYNO_ON="yes" ;;
esac
if [ ! -d ${NMODULES} ] && [ -f ${PJSON} ]; then
  if [ ! -z ${USER_NAME+x} ]; then
    if [ "$SYNO_ON" = "yes" ]; then
      helper --proc=install --dir="/app" --target="/app"  && \
      chown -R ${PUID}:${PGID} /nodepath && \
      cp -r /nodepath/app/node_modules /app && \
      chown -R ${PUID}:${PGID} /app/node_modules
      echo "Install nodepath done!"
    else
      pnpm_install
      # Not chained behind the install: pnpm's non-zero exit must not skip this,
      # or node_modules would stay owned by root.
      [ -d ${NMODULES} ] && chown -R ${PUID}:${PGID} ${NMODULES}
    fi
  else
    if [ "$SYNO_ON" = "yes" ]; then
      helper --proc=install --dir="/app" --target="/app"
    else
      pnpm_install
    fi
  fi
  echo "Install node_modules done!"
fi

echo "init-project-config done!"

FPYVENV="/app/pyvenv"
if [ ! -z ${PYVENV} ] && [ -d ${FPYVENV} ]; then
    echo "Activate python virtual environment"
    source ${FPYVENV}/bin/activate                
fi

if [ ! -z ${INTERPRETER} ]; then
    RUNENGINE=$INTERPRETER
fi

if [ "$RUNENGINE" = "python" ]; then
    script="app.py"
fi

# MAIN_APP names the entry script explicitly. It was documented and passed by
# docker-compose.yml, but never read here, so the name stayed hardcoded.
if [ ! -z ${MAIN_APP+x} ]; then
    script="$MAIN_APP"
fi

# Trigger internal dummny web server if the script no exists
if [ ! -f "${PRJDIR}/${script}" ]; then
    # Falling back to the dummy server would hide a typo in MAIN_APP
    if [ ! -z ${MAIN_APP+x} ]; then
        echo "ERROR: MAIN_APP='$MAIN_APP' not found at ${PRJDIR}/${script}" >&2
        exit 1
    fi
    PRJDIR="/scripts"
    if [[ "$RUNENGINE" == "python" ]]; then
        script="app.py"
    else 
        script="app.js"
    fi    
fi

set -e
set -- "${RUNENGINE}" "${PRJDIR}/${script}" "--user=${USER_NAME}" "--homedir=/home/${USER_NAME}" "--mode=${RUN_MODE}" "--engine=${RUN_ENGINE}" "--sudopwd=$USER_PASSWORD"

# echo "$@"
exec "$@"
