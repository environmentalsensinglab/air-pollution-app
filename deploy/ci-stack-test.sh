#!/bin/bash
# CI's test of the deploy kit against the full production setup (Caddy, API,
# worker, beat, Postgres, Redis) on one machine, with throwaway settings:
#
#   1. a first deploy with deploy.sh, checked by smoke-test.sh;
#   2. a database copy that restore-test.sh can load;
#   3. a deliberately broken version (it migrates the database, then crashes)
#      which deploy.sh must refuse and roll back by itself: the old code, the
#      old web app, and the database as it was.
#
#   deploy/ci-stack-test.sh <built web folder>
#
# It commits the broken version in this checkout, so run it on a throwaway
# clone (CI's checkout is one). Needs Docker, git, flock, curl and brotli.
# To run it on a Mac, inside a Linux container that drives the Mac's Docker,
# set AIR_LOCAL_URL=http://host.docker.internal (the container's 127.0.0.1 is
# not where Caddy listens).
set -euo pipefail

WEB_BUILD="${1:?usage: $0 <built web folder>}"
cd "$(dirname "$0")/.."
REPO="$(pwd)"
[ -f "$WEB_BUILD/index.html" ] || { echo "no web build in $WEB_BUILD" >&2; exit 1; }

dc() { docker compose -p air -f docker-compose.prod.yml --env-file .env.prod "$@"; }
psql_q() { dc exec -T postgres sh -c "psql -tA -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" -c \"$1\""; }
step() { printf '\n=== %s\n' "$*"; }
fail() { echo "FAILED: $*" >&2; dc logs --tail 60 >&2 || true; exit 1; }

step "settings with throwaway values"
gen() { head -c 36 /dev/urandom | base64 | tr -d '/+=\n'; }
cat > .env.prod <<EOF
POSTGRES_DB=air_db
POSTGRES_USER=air_user
POSTGRES_PASSWORD=$(gen)
REDIS_PASSWORD=$(gen)
SITE_ADDRESS=:80
ENVIRONMENT=production
DEBUG=false
SECRET_KEY=$(gen)
CORS_ORIGINS=["https://air.example.org"]
CORS_ALLOW_CREDENTIALS=false
ALLOWED_HOSTS=["air.example.org","host.docker.internal"]
PUBLIC_APP_URL=https://air.example.org
EMAIL_BACKEND=console
EOF

step "publish the web server's ports on this machine only"
# Some GitHub runners have a proxy of their own on 127.0.0.2:443, so publishing
# 443 on every address fails with "address already in use". 127.0.0.1 alone does
# not clash, and is all this test uses. Only this throwaway checkout changes:
# production publishes on every address.
sed -i.orig -E 's/^( *- ")((80:80|443:443|443:443\/udp)")/\1127.0.0.1:\2/' docker-compose.prod.yml
rm docker-compose.prod.yml.orig
[ "$(grep -c '^ *- "127\.0\.0\.1:' docker-compose.prod.yml)" = 3 ] \
  || fail "the published ports in docker-compose.prod.yml are not as expected"

step "web build packed as GitHub's deploy packs it"
pack="$(mktemp -d)"
cp -R "$WEB_BUILD/." "$pack/"
deploy/precompress.sh "$pack"
SHA="$(git rev-parse HEAD)"
mkdir -p web/incoming
tar -czf "web/incoming/$SHA.tar.gz" -C "$pack" .
rm -rf "$pack"

step "first deploy"
deploy/deploy.sh deploy "$SHA" --local || fail "first deploy"
deploy/deploy.sh status

step "a database copy restores"
dc exec -T postgres sh -c 'pg_dump -Fc -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$REPO/.deploy/ci.dump"
deploy/restore-test.sh "$REPO/.deploy/ci.dump" --allow-empty || fail "restore test"

step "a broken version rolls back by itself"
before="$(psql_q 'SELECT version_num FROM alembic_version')"
[ -n "$before" ] || fail "no migration revision after the first deploy"
cat > backend/alembic/versions/zz_ci_broken.py <<EOF
"""CI only: a migration that runs, in a version whose API then crashes."""
import sqlalchemy as sa
from alembic import op

revision = "zz_ci_broken"
down_revision = "$before"


def upgrade():
    op.create_table("ci_broken_marker", sa.Column("id", sa.Integer, primary_key=True))


def downgrade():
    op.drop_table("ci_broken_marker")
EOF
printf '\nraise SystemExit("broken on purpose by deploy/ci-stack-test.sh")\n' >> backend/app/main.py
git add backend/alembic/versions/zz_ci_broken.py backend/app/main.py
git -c user.email=ci@example.org -c user.name=CI commit -q -m "CI: broken on purpose" --no-verify
BAD="$(git rev-parse HEAD)"
# The same web build (deploy.sh removed the upload once it was deployed).
tar -czf "web/incoming/$BAD.tar.gz" -C "web/releases/$SHA" .

if DEPLOY_HEALTH_TIMEOUT=150 deploy/deploy.sh deploy "$BAD" --local; then
  fail "the broken version was accepted"
fi
[ "$(cat .deploy/current)" = "$SHA" ] || fail "deploy state does not name the good version"
[ "$(git rev-parse HEAD)" = "$SHA" ] || fail "the code was not put back"
[ "$(readlink web/current)" = "releases/$SHA" ] || fail "the web app was not put back"
[ "$(psql_q 'SELECT version_num FROM alembic_version')" = "$before" ] || fail "the migration revision was not put back"
[ -z "$(psql_q "SELECT to_regclass('ci_broken_marker')")" ] || fail "the broken migration's table is still there"
deploy/smoke-test.sh "${AIR_LOCAL_URL:-http://127.0.0.1}" --timeout 60 || fail "the good version does not work after the rollback"

step "all deploy kit checks passed"
