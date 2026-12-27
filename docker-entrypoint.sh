#!/bin/sh
set -eu

: "${TS3_HOST:=}"
: "${TS3_PORT:=9987}"
: "${TS3_FILE_PORT:=30033}"
: "${TS3_NAME:=Teamspeak Server}"
: "${TS3_NOTICE=五湖四海，开一局！}"
: "${TS3_ADMIN_PASSWORD:=}"

validate_port() {
  case "$2" in
    ''|*[!0-9]*)
      echo "error: $1 must be a number, got '$2'" >&2
      exit 1
      ;;
  esac
  if [ "$2" -lt 1 ] || [ "$2" -gt 65535 ]; then
    echo "error: $1 must be between 1 and 65535, got '$2'" >&2
    exit 1
  fi
}

validate_port TS3_PORT "$TS3_PORT"
validate_port TS3_FILE_PORT "$TS3_FILE_PORT"

json_escape() {
  printf '%s' "$1" | /bin/busybox awk '
    BEGIN { ORS = "" }
    {
      if (NR > 1) printf "\\n"
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (c == "\\") printf "\\\\"
        else if (c == "\"") printf "\\\""
        else if (c == "\t") printf "\\t"
        else if (c == "\r") printf "\\r"
        else if (c == "<") printf "\\u003c"
        else if (c == ">") printf "\\u003e"
        else if (c == "&") printf "\\u0026"
        else printf "%s", c
      }
    }
  '
}

ts3_escape() {
  printf '%s' "$1" | /bin/busybox awk '
    BEGIN { ORS = "" }
    {
      if (NR > 1) printf "\\n"
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (c == "\\") printf "\\\\"
        else if (c == "/") printf "\\/"
        else if (c == " ") printf "\\s"
        else if (c == "|") printf "\\p"
        else if (c == "\t") printf "\\t"
        else if (c == "\r") printf "\\r"
        else if (c == "\v") printf "\\v"
        else if (c == "\f") printf "\\f"
        else if (c == "\b") printf "\\b"
        else printf "%s", c
      }
    }
  '
}

printf 'window.TS3_CONFIG = {"name":"%s","host":"%s","port":%s,"notice":"%s"};\n' \
  "$(json_escape "$TS3_NAME")" \
  "$(json_escape "$TS3_HOST")" \
  "$TS3_PORT" \
  "$(json_escape "$TS3_NOTICE")" \
  > /www/config.js

# 宿主机挂载目录可能由 Docker 以 root 创建，先修正属主再降权运行。
chown -R ts3:ts3 /var/ts3server

/bin/busybox httpd -u ts3:ts3 -f -p 8080 -h /www &

cd /var/ts3server

set -- \
  "default_voice_port=$TS3_PORT" \
  "voice_ip=0.0.0.0,0::0" \
  "filetransfer_port=$TS3_FILE_PORT" \
  "filetransfer_ip=0.0.0.0,0::0" \
  "query_port=10011" \
  "query_ssh_port=10022" \
  "query_protocols=raw,ssh" \
  "dbsqlpath=/opt/ts3server/sql/" \
  "serverquerydocs_path=/opt/ts3server/serverquerydocs/" \
  "licensepath=/var/ts3server/" \
  "logpath=/var/ts3server/logs/" \
  "$@"

if [ -n "$TS3_ADMIN_PASSWORD" ]; then
  set -- "$@" "serveradmin_password=$(ts3_escape "$TS3_ADMIN_PASSWORD")"
fi

exec setpriv --reuid=ts3 --regid=ts3 --init-groups /opt/ts3server/ts3server "$@"
