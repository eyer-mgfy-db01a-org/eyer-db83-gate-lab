#!/bin/bash
# DB83 lab: the repository's test step, wired the way Mergify's Test Engine documents it.
# "A quarantined test still runs, but its failures no longer fail your CI."
# "The step's exit code already accounts for quarantine and retries."
# So this step runs the suite, and when a test fails it asks Mergify whether that
# test is in a state (quarantined / skipped). A quarantined failure does not fail the step.
set -u
OWNER=eyer-mgfy-db01a-org
REPO=eyer-db83-gate-lab

python3 ci/db83_tests.py
RC=$?
if [ "$RC" -eq 0 ]; then
  echo "db83: every test passed"
  exit 0
fi

echo "db83: the suite reported failures:"
cat failed-tests.txt

# Mint the job's Mergify CI token from its GitHub-signed OIDC identity.
AUDQ=$(python3 -c "import urllib.parse;print(urllib.parse.quote('https://api.mergify.com',safe=''))")
curl -sS -m 30 -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
  -H "Accept: application/json" "${ACTIONS_ID_TOKEN_REQUEST_URL}&audience=${AUDQ}" -o idresp.json
python3 -c "import json;print(json.load(open('idresp.json'))['value'])" > id_token.txt
python3 -c "import json;print(json.dumps({'id_token':open('id_token.txt').read().strip()}))" > exchange.json
curl -sS -m 30 -X POST -H 'Content-Type: application/json' --data-binary @exchange.json \
  https://api.mergify.com/v1/ci/oidc/exchange -o mrt.json
MRT=$(python3 -c "import json;print(json.load(open('mrt.json')).get('token',''))")
if [ -z "$MRT" ]; then
  echo "db83: no Mergify CI token, the failure stands"
  exit 1
fi
echo "db83: Mergify CI token minted"

# Ask Mergify for the states of this repository's tests.
curl -sS -m 30 -H "Authorization: Bearer $MRT" \
  "https://api.mergify.com/v1/ci/${OWNER}/repositories/${REPO}/test-states?per_page=100" -o states.json
echo "db83: test states as Mergify serves them:"
python3 - <<'PY'
import json
d = json.load(open('states.json'))
for s in d.get('test_states', []):
    print("  %s state=%s branch=%s reason=%s" % (
        s.get('test_name'), s.get('state'), s.get('branch_name'), s.get('reason')))
PY

# A failing test that Mergify holds in a state does not fail this step.
python3 - <<'PY'
import json, sys
states = json.load(open('states.json')).get('test_states', [])
held = set()
for s in states:
    if s.get('state') in ('quarantined', 'skipped'):
        held.add(s.get('test_name'))
        for n in s.get('junit_names') or []:
            held.add(n)
failed = [l.strip() for l in open('failed-tests.txt') if l.strip()]
still = [f for f in failed if f not in held]
for f in failed:
    print("%s: %s" % ("HELD BY MERGIFY" if f in held else "STILL FAILING", f))
sys.exit(1 if still else 0)
PY
RC=$?
echo "db83: step exit code $RC"
exit $RC
