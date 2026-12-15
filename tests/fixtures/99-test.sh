export TEST_INIT_EXPORT=preserved
if [[ "${TEST_INIT_FAIL:-false}" == true ]]; then
  return 23
fi

if [ "${TEST_PRESERVE_CACHE:-false}" = true ]; then
  test "$(cat /tmp/cache-sentinel)" = original-cache
  test "$(cat /tmp/transient-sentinel)" = original-transient
  if grep -Eq '^(redis enable|cache flush)' /tmp/wp-calls; then exit 1; fi
  if [ "${TEST_EXPECT_DROPIN}" = absent ]; then
    test ! -f /var/www/html/wp-content/object-cache.php
  else
    test "$(cat /var/www/html/wp-content/object-cache.php)" = "$TEST_EXPECT_DROPIN"
  fi
fi

if [ -n "${TEST_REDIS_PLUGIN:-}" ]; then
  reset="$(grep -nF 'eval global $wpdb; foreach (array_merge(array("alloptions", "notoptions")' /tmp/wp-calls | cut -d: -f1 || true)"
  if [ "$TEST_REDIS_PLUGIN" = absent ]; then
    test -z "$reset"
  else
    dropin="$(grep -n '^eval-file /usr/local/bin/wordpress-object-cache.php$' /tmp/wp-calls | cut -d: -f1)"
    test "$(printf '%s\n' "$reset" | grep -c .)" -eq 1
    test "$reset" -gt "$dropin"
  fi
fi

if [ -n "${TEST_EXPECT_UPDATES:-}" ]; then
  updates=0
  if [ -f /tmp/dropin-updates ]; then
    updates="$(wc -l < /tmp/dropin-updates)"
  fi
  test "$updates" -eq "$TEST_EXPECT_UPDATES"
fi
