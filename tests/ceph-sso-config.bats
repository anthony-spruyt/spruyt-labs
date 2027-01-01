#!/usr/bin/env bats
#
# The toolbox sso-config script sets up dashboard single sign-on only when it is not already on, and reports
# the real outcome. Every external command is a stub. Ref #4782

REPO_ROOT="${BATS_TEST_DIRNAME}/.."
RELEASE="${REPO_ROOT}/cluster/apps/rook-ceph/rook-ceph-cluster/app/release.yaml"
METADATA='<md:EntityDescriptor entityID="idp-marker"><md:IDPSSODescriptor/></md:EntityDescriptor>'

# Mirrors Flux substitution: $${x} reaches bash as ${x}, any other ${x} is replaced before bash sees it.
extract_script() {
  yq -e '.spec.postRenderers[].kustomize.patches[].patch' "${RELEASE}" |
    yq -e '.[] | select(.path == "/spec/template/spec/initContainers") | .value[] | select(.name == "sso-config") | .args[0]' |
    sed -e 's/\$\${/@@OPEN@@/g' \
      -e 's/\${EXTERNAL_DOMAIN}/example.test/g' \
      -e 's/\${[^}]*}//g' \
      -e 's/@@OPEN@@/${/g' \
      -e "s#/etc/ceph/#${WORK}/#g"
}

setup() {
  WORK="$(mktemp -d)"
  BIN="${WORK}/bin"
  mkdir "${BIN}"
  touch "${WORK}/ceph.conf" "${WORK}/keyring" "${WORK}/calls"
  printf '%s\n' "${METADATA}" >"${WORK}/response"
  extract_script >"${WORK}/script.sh"

  # As in Ceph, a successful "sso setup" already turns SAML2 on.
  cat >"${BIN}/ceph" <<'EOF'
#!/bin/bash
work="$(cd "$(dirname "$0")/.." && pwd)"
case "$1 $2 $3" in
"health  ") echo HEALTH_OK ;;
"dashboard ac-user-show "*)
  [ -f "${work}/user" ] || { echo "Error ENOENT" >&2; exit 2; }
  echo '{"username": "record-marker"}'
  ;;
"dashboard ac-user-create "*)
  echo ac-user-create >>"${work}/calls"
  [ ! -f "${work}/create-fails" ] || { echo "create-stderr" >&2; exit 1; }
  echo '{"username": "record-marker"}'
  ;;
"dashboard sso status")
  if [ -f "${work}/enabled" ]; then
    echo 'SSO is "enabled" with "SAML2" protocol.'
  else
    echo 'SSO is "disabled".'
  fi
  ;;
"dashboard sso setup")
  echo sso-setup >>"${work}/calls"
  printf '%s' "$6" >"${work}/idp-metadata"
  [ ! -f "${work}/setup-fails" ] || { echo "setup-stderr" >&2; exit 22; }
  [ -f "${work}/stays-disabled" ] || touch "${work}/enabled"
  echo '{"idp": {"x509cert": "settings-marker"}}'
  ;;
"dashboard sso enable")
  echo sso-enable >>"${work}/calls"
  [ ! -f "${work}/enable-fails" ] || { echo "enable-stderr" >&2; exit 1; }
  echo 'SSO is "enabled" with "saml2" protocol.'
  ;;
esac
EOF
  # Without -L the endpoint's redirect yields an empty body and exit 0.
  cat >"${BIN}/curl" <<'EOF'
#!/bin/bash
work="$(cd "$(dirname "$0")/.." && pwd)"
echo curl >>"${work}/calls"
n="$(grep -cx curl "${work}/calls")"
[ ! -f "${work}/fail-${n}" ] || exit 22
[[ "$*" =~ (^|\ )-[a-zA-Z]*L ]] || exit 0
if [ -f "${work}/response-${n}" ]; then cat "${work}/response-${n}"; else cat "${work}/response"; fi
EOF
  # The kill ends a wait loop that would otherwise never finish
  cat >"${BIN}/sleep" <<'EOF'
#!/bin/bash
work="$(cd "$(dirname "$0")/.." && pwd)"
echo sleep >>"${work}/calls"
[ "$(grep -cx sleep "${work}/calls")" -lt 10 ] || kill "$PPID"
EOF
  printf '#!/bin/bash\nexit 0\n' >"${BIN}/radosgw-admin"
  chmod +x "${BIN}"/*
}

teardown() {
  rm -rf "${WORK}"
}

# Every outcome must include the Grafana and Alertmanager settings, without printing records or metadata.
run_script() {
  run env PATH="${BIN}:/usr/bin:/bin" SAML_ADMIN_EMAIL=admin@example.test \
    timeout 10 bash -c "$(<"${WORK}/script.sh")"
  echo "${output}"
  [ "${status}" -eq "${1:-0}" ]
  [[ "${output}" == *"Grafana and Alertmanager endpoints configured"* ]]
  [[ "${output}" != *marker* ]]
}

calls() {
  grep -cx "$1" "${WORK}/calls" || true
}

expect_setup_failure() {
  [[ "${output}" == *"SAML SSO setup failed"* ]]
  [[ "${output}" != *"configured successfully"* ]]
}

@test "an existing SAML2 sign-on is detected and left alone" {
  touch "${WORK}/user" "${WORK}/enabled"
  run_script
  [[ "${output}" == *"SAML SSO already configured"* ]]
  [ "$(calls curl)" -eq 0 ]
  [ "$(calls sso-setup)" -eq 0 ]
  [ "$(calls sso-enable)" -eq 0 ]
}

@test "a missing user is created and sign-on is set up from the metadata content" {
  run_script
  [ "$(calls ac-user-create)" -eq 1 ]
  [ "$(calls sso-enable)" -eq 1 ]
  [ "$(<"${WORK}/idp-metadata")" = "${METADATA}" ]
  [[ "${output}" == *"SAML admin user created"* ]]
  [[ "${output}" == *"SAML SSO configured successfully"* ]]
}

@test "an existing user is not created again" {
  touch "${WORK}/user"
  run_script
  [ "$(calls ac-user-create)" -eq 0 ]
  [[ "${output}" == *"SAML admin user already exists"* ]]
}

@test "a failed user create is reported with its error" {
  touch "${WORK}/create-fails"
  run_script
  [[ "${output}" == *"create-stderr"* ]]
  [[ "${output}" != *"SAML admin user created"* ]]
}

@test "a failed setup is reported as failed" {
  touch "${WORK}/setup-fails"
  run_script
  expect_setup_failure
  [ "$(calls sso-enable)" -eq 0 ]
}

@test "a failed enable is reported as failed" {
  touch "${WORK}/enable-fails"
  run_script
  expect_setup_failure
}

@test "sign-on that still reads disabled afterwards is reported as failed" {
  touch "${WORK}/stays-disabled"
  run_script
  expect_setup_failure
}

@test "setup waits until the response is identity provider metadata" {
  : >"${WORK}/response-1"
  echo '<html><body>starting</body></html>' >"${WORK}/response-2"
  echo 'Bad Gateway' >"${WORK}/response-3"
  touch "${WORK}/fail-4"
  # Setup would turn SAML2 on for this, and the next start would read it as configured
  echo '<md:EntityDescriptor entityID="idp-marker"/>' >"${WORK}/response-5"
  run_script
  [ "$(calls curl)" -eq 6 ]
  [ "$(calls sso-setup)" -eq 1 ]
  [ "$(<"${WORK}/idp-metadata")" = "${METADATA}" ]
}

@test "metadata that never arrives does not hold back the dashboard settings" {
  echo 'Bad Gateway' >"${WORK}/response"
  # 143: the sleep stub killed the wait
  run_script 143
  [ "$(calls sso-setup)" -eq 0 ]
}
