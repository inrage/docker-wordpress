#!/usr/bin/env bash

set -e

reset_cached_options() {
  if ! wp eval 'global $wpdb; foreach (array_merge(array("alloptions", "notoptions"), $wpdb->get_col("SELECT option_name FROM {$wpdb->options}")) as $name) { wp_cache_delete($name, "options"); }' --skip-plugins --skip-themes; then
    echo "Could not reset cached WordPress options." >&2
  fi
}

start_redis() {
  if wp redis &>/dev/null; then
    wp eval-file /usr/local/bin/wordpress-object-cache.php
    reset_cached_options
  else
    echo "Redis is not installed... skipping Redis commands."
  fi
}

_gotpl() {
  if [[ -f "/etc/gotpl/$1" ]]; then
    gotpl "/etc/gotpl/$1" >"$2"
  fi
}

wordpress_ready() {
  local deadline=$((SECONDS + ${WORDPRESS_DB_WAIT:-60}))
  local error_file
  local error

  if ! wp core version &>/dev/null; then
    echo "WordPress core not found... skipping WordPress setup."
    return 1
  fi

  error_file="$(mktemp)"
  while ! CONTENT_DIR="$(wp eval 'echo WP_CONTENT_DIR;' --skip-plugins --skip-themes 2>"${error_file}")"; do
    error="$(grep -m 1 . "${error_file}" || true)"
    if grep -q "is not installed" "${error_file}" || ((SECONDS >= deadline)); then
      echo "WordPress is not ready (${error})... skipping WordPress setup." >&2
      rm -f "${error_file}"
      return 1
    fi
    echo "Waiting for WordPress (${error})..."
    sleep 5
  done
  rm -f "${error_file}"

  if [[ ! -d "${CONTENT_DIR}" ]]; then
    echo "WordPress is not ready (WP_CONTENT_DIR is not a directory)... skipping WordPress setup." >&2
    return 1
  fi
}

wordpress_boot() {
  local error
  local status=0

  error="$(wp eval '' 2>&1)" || status=$?
  if ((status == 0)); then
    return 0
  fi

  if [[ "${error}" == *'Could not generate WP Rocket '* ]]; then
    printf '%s\n' "${error}" >&2
    exit "${status}"
  fi

  echo "WordPress is not ready ($(grep -m 1 . <<<"${error}" || true))... skipping WordPress setup." >&2
  return 1
}

if [[ "${WORDPRESS_NO_CREATE_CONFIG}" != "true" ]]; then
  _gotpl "wp-config.php.tmpl" "/var/www/html/wp-config.php"
fi

if wordpress_ready; then
  mkdir -p "${CONTENT_DIR}/mu-plugins"
  _gotpl "production.php.tmpl" "${CONTENT_DIR}/mu-plugins/production.php"

  ## Create upgrade directory
  if [[ ! -d "${CONTENT_DIR}/upgrade" ]]; then
    mkdir -p "${CONTENT_DIR}/upgrade"
  fi

  if wordpress_boot; then
    start_redis
  fi
fi
