#!/usr/bin/env bash
# Lets users log in to Keycloak with their LDAP account by adding an LDAP provider named
# LDAP_PROVIDER_NAME to the realm (Keycloak admin console: User federation).
#
# The keycloak-ldap Job runs this on every helm install/upgrade when ldap.enabled is true.
# Setup steps: see "LDAP Federation Support" in helm/README.md.
#
# If a provider with that name already exists, this does nothing. Re-creating it would delete every 
# user it imported, so change an existing provider in the admin console instead.
#
# Keycloak only connects if it trusts the LDAP server's certificate: put the server's CA
# certificate in helm/config/keycloak-certificates.
#
# Usage: configure-ldap.sh
# Environment variables, set by the Job:
#   KEYCLOAK_URL,             Keycloak URL
#   KEYCLOAK_ADMIN,           Keycloak admin username
#   KEYCLOAK_ADMIN_PASSWORD   Keycloak admin password
#   KEYCLOAK_REALM            realm to add the provider to, from global.environment.keycloak.realm in values.yaml
#   LDAP_PROVIDER_NAME        name shown under User federation, e.g. ldap-example
#   LDAP_CONNECTION_URL       e.g. ldaps://ldap.example.org
#   LDAP_USERS_DN             where the user accounts are, e.g. cn=users,cn=accounts,dc=example,dc=org
#   LDAP_USERNAME_ATTRIBUTE   LDAP attribute users log in with (becomes the Keycloak username), e.g. uid
set -euo pipefail

# kcadm (Keycloak's admin command line tool) saves its login in $HOME. On OpenShift the pod runs as 
# a random user that can't write to its home folder, so use /tmp, and delete the login when done.
export HOME=/tmp
trap 'rm -rf /tmp/.keycloak' EXIT

REALM="$KEYCLOAK_REALM"
KCADM=/opt/keycloak/bin/kcadm.sh
NAME="$LDAP_PROVIDER_NAME"

# Keycloak may still be starting, so keep trying to log in.
# If it never comes up, the Job's time limit (activeDeadlineSeconds) stops this.
until $KCADM config credentials --server "$KEYCLOAK_URL" --realm master \
  --user "${KEYCLOAK_ADMIN:-admin}" --password "$KEYCLOAK_ADMIN_PASSWORD"; do
  echo "Waiting for Keycloak at $KEYCLOAK_URL"
  sleep 10
done

if [[ -n "$($KCADM get components -r "$REALM" -q name="$NAME" --fields id --format csv --noquotes)" ]]; then
  echo "LDAP provider $NAME already exists in realm $REALM, nothing to do. Skipping."
  exit 0
fi

# Retrieve the Realm ID, see $REALM defined above.
REALM_ID=$($KCADM get "realms/$REALM" --fields id --format csv --noquotes)

# Keycloak User Federation settings for the LDAP provider
SETTINGS=(
  -s name="$NAME"
  -s providerId=ldap
  -s providerType=org.keycloak.storage.UserStorageProvider
  -s parentId="$REALM_ID"
  -s 'config.enabled=["true"]'
  -s 'config.priority=["0"]'
  -s 'config.vendor=["other"]'
  -s "config.connectionUrl=[\"$LDAP_CONNECTION_URL\"]"
  -s 'config.useTruststoreSpi=["always"]'
  -s 'config.connectionPooling=["false"]'
  -s 'config.authType=["none"]'
  -s "config.usersDn=[\"$LDAP_USERS_DN\"]"
  -s 'config.searchScope=["1"]'
  -s "config.usernameLDAPAttribute=[\"$LDAP_USERNAME_ATTRIBUTE\"]"
  -s 'config.rdnLDAPAttribute=["uid"]'
  -s 'config.uuidLDAPAttribute=["uid"]'
  -s 'config.userObjectClasses=["inetOrgPerson, organizationalPerson"]'
  -s 'config.pagination=["false"]'
  -s 'config.editMode=["READ_ONLY"]'
  -s 'config.importEnabled=["true"]'
  -s 'config.syncRegistrations=["true"]'
  -s 'config.trustEmail=["false"]'
  -s 'config.fullSyncPeriod=["-1"]' # -1 = Off (setting stores how often to sync, in seconds)
  -s 'config.changedSyncPeriod=["-1"]' # -1 = Off (setting stores how often to sync, in seconds)
)

# Keycloak also adds its default mappers (username, email, first name, last name) on creation.
echo "Creating LDAP provider $NAME (username attribute: $LDAP_USERNAME_ATTRIBUTE)"
PROVIDER_ID=$($KCADM create components -r "$REALM" "${SETTINGS[@]}" -i)

# The default "first name" mapper reads cn (the full name), so read the first name from givenName instead.
FIRST_NAME_MAPPER_ID=$($KCADM get components -r "$REALM" -q parent="$PROVIDER_ID" -q name="first name" --fields id --format csv --noquotes)
$KCADM update "components/$FIRST_NAME_MAPPER_ID" -r "$REALM" -s 'config."ldap.attribute"=["givenName"]'

echo "User federation created for $NAME."
