## Pre-requisites

1. Helm
2. Minikube
3. Local certificates

## Installing Minikube and Helm

 * Minikube [instructions](https://aafc-bicoe.github.io/dina-local-deployment/#_minikube)
 * Helm [instructions](https://aafc-bicoe.github.io/dina-local-deployment/#_helm)

## Deploying application

### Local certificates

Local certificates are required to run the application locally without having warnings from the browser.

If you already have the certificates from the docker-compose based local deployment, you can copy them.
Otherwise, see [instructions](https://aafc-bicoe.github.io/dina-local-deployment/#_local_certificates) and make sure to install them in `helm/config/certs`.

### hosts file

Edit etc/hosts file map ingress ip to addresses used:

Get ingress ip:

```
minikube kubectl -- get nodes -o wide
```

Sample output:
```
NAME       STATUS   ROLES           AGE     VERSION   INTERNAL-IP    EXTERNAL-IP   OS-IMAGE             KERNEL-VERSION     CONTAINER-RUNTIME
minikube   Ready    control-plane   4d18h   v1.27.4   192.168.49.2   <none>        Ubuntu 22.04.2 LTS   6.2.0-36-generic   docker://24.0.4
```
Ingress IP is listed under 'INTERNAL-IP'

In `/etc/hosts` file, add the following lines:
 
```
<INGRESS IP> dina.local
<INGRESS IP> keycloak.dina.local
```

### Passwords

Unless a password is explicitly provided in `values.yaml`, the chart will automaticly generate them and store them in a secret for future run. The default behavior is auto-generating the secrets and the passwords in global.environment.config block are left empty for that purpose. Should the user prefer to provide static passwords, that is where they should do it.

To get an auto-generated password (e.g. login in Keycloak admin console) : `kubectl get secrets keycloak-admin-secret -o json | jq .data.password | tr -d '"' | base64 -d` or `kubectl get secret keycloak-admin-secret -o jsonpath="{.data.password}" | base64 --decode`

### Deploy chart

From dina-local-deployment root:

`helm install dina-helm ./helm -f helm/values.yaml`

To redeploy the chart:

`helm upgrade dina-helm ./helm -f helm/values.yaml`

Note that Keycloak skips the starter realm import when the `dina` realm already exists, so an upgrade doesn't change existing users. 

If your realm still has the former `cnc-su` user instead of `dina-su`, set the `http_client` username and password under `global.environment.config.search_cli` and `global.environment.config.dina_export_api` to `cnc-su` in your values file.

To remove the chart: 

`helm uninstall dina-helm`

### LDAP Federation Support (optional)

To let users log in to Keycloak with an LDAP account:

1. Put the LDAP server's CA certificate (`.pem`) in `helm/config/keycloak-certificates`.

2. In your override values file, set `global.environment.config.keycloak.ldap.enabled: true`. Check `username_attribute`: it becomes the Keycloak username, so keep it matching the existing usernames.

Here is an example of what your override file can include:

```yaml
global:
  environment:
    config:
      keycloak:
        ldap:
          enabled: true
          provider_name: ldap-example
          connection_url: ldaps://ldap.example.org
          users_dn: cn=users,cn=accounts,dc=example,dc=org
          username_attribute: mail
```

3. `helm upgrade dina-helm ./helm -f helm/values.yaml -f helm/ldap-values-override.yaml`. The `keycloak-ldap` Job adds an LDAP provider named `provider_name` to the `dina` realm. It does nothing if a provider with that name already exists, so change an existing provider in the admin console (under User federation).


### Deploying chart in OKD environment or alternative environments.

From dina-local-deployment root

`helm install dina-helm ./helm -f helm/values.yaml -f helm/<additional_value_injection.yaml>`

In Helm, when multiple injection values are passed as arguments, such as in this example, the rightmost file takes precedence in overriding previously injected values.

Note that if you require additional alternative override values it is always preferrable to define it in a new injection file.

### Restore Database Dump and Reset User Credentials 

1. You will need a pgdump .sql file to restore from. This can be generated using the following command:

```bash
pg_dumpall -U <username> -h <hostname> -f dina_backup.sql
```

2. The restore must be encrypted in base64:

```bash
base64 dina_backup.sql > dina_backup.sql.b64 
```

3. Mount the file into the init-db container

See the Mounting Directories section below for instructions on mounting a folder. The examples in that section are specific to mounting a backup SQL file.

4. Create an override file in `/helm` to restore the database.

This file can be named `restore-db.yaml` for example:

```yaml
global:
  environment:
    config:
      db_init:
        restore_db: true
        db_dump_file_path: /opt/pgrestore/data/dina_backup.sql.b64
```

If the db-restore-job already exists, it will need to be deleted first:

```bash
kubectl delete job db-restore-job -n <your-namespace>
```

Install/Upgrade the new changes:

```bash
helm install dina-helm ./helm -f helm/values.yaml -f helm/restore-db.yaml
```

5. Optional - Reset the dina module user credentials

This file can be named `reset-dina-modules.yaml` for example.

```yaml
global:
  environment:
    config:
      db_init:
        reset_users: true
        dina_db: agent collection dina_user object_store seqdb export
```

The `dina_db` environment variable contains all of the modules that will be reset.

If the db-restore-job already exists, it will need to be deleted first:

```bash
kubectl delete job db-restore-job -n <your-namespace>
```

Install/Upgrade the new changes:

```bash
helm upgrade dina-helm ./helm -f helm/values.yaml -f helm/reset-dina-modules.yaml
```

6. Optional - Reset a generic user credentials (keycloak for example)

This file can be named `reset-keycloak.yaml` for example.

```yaml
global:
  environment:
    config:
      db_init:
        reset_users: true
        db_user: keycloak_user
        db_password: 
          valueFrom:
            secretKeyRef:
              name: dina-db-secret
              key: password
```

In the example above, this will use the `dina-db-secret` that was automatically generated.

If the db-restore-job already exists, it will need to be deleted first:

```bash
kubectl delete job db-restore-job -n <your-namespace>
```

Install/Upgrade the new changes:

```bash
helm upgrade dina-helm ./helm -f helm/values.yaml -f helm/reset-keycloak.yaml
```

7. Deploy as normal which will re-enable all the containers:

```bash
helm upgrade dina-helm ./helm -f helm/values.yaml
```

### Building Local Images

In order to use local images with MiniKube you will need to run the following command:

`minikube image load object-store-api:dev`

Then it can be changed in the values.yaml file (images are top-level keys, one per module):

```yaml
objectstoreapi:
  image:
    repository: dina-db-init-container
    tag: dev
```

### Mounting Directories

The following minikube command will allow you to mount a directory to a container inside of your local cluster:

`minikube mount <source directory>:<target directory>`

This command will need to stay running in it's own terminal.

Then the volume will need to be defined in the `helm/templates/deployments` or `helm/templates/jobs` yaml file for the specific container. 

The example below is for the `helm/templates/jobs/db-restore.yaml` to mount a SQL dump for restoring the database. You will first need to add it to the `volumeMounts:` and `volumes:` sections:

```bash
minikube mount ./sql-dump:/opt/pgrestore/data/
```

```yaml
          volumeMounts:
            - name: sql-dump-volume
              mountPath: /opt/pgrestore/data/
```

```yaml
      volumes:
        - name: sql-dump-volume
          hostPath:
            path: "/opt/pgrestore/data/"
```

### Persistent storage / GPSC shared storage (OpenShift)

By default the chart creates and owns all of its own storage. Set `persistence.enabled: false` in 
`values.yaml` to instead mount one existing PVC (`persistence.pvcName`) for every volume, isolated 
from each other by `subPath`.

The GPSC also requires a specific service account (`serviceAccountName`) and a UID for the run as 
user security context (`securityContextRunAsUser`).

An override file should be provided that supplies the following:

```yaml
global:
  environment:
    isOpenShift: true

serviceAccountName: REPLACE_ME
securityContextRunAsUser: REPLACE_ME

persistence:
  enabled: false
  pvcName: REPLACE_ME # mount name
  subPathPrefix: REPLACE_ME # instance folder in the PVC, e.g. dina-test
```

A full template is provided in `helm/openshift.yaml` (keep the real copy with credentials out of this repo):

```bash
helm install dina-helm ./helm -f helm/values.yaml -f helm/openshift.yaml
```

#### Migrating existing data to the shared PVC

Only the database and the object store files need to be moved:

| Data | Previous location | Action |
|---|---|---|
| PostgreSQL (all modules + Keycloak) | PVC `postgres-data-<release>-dina-db-0` | Dump database and restore |
| Object store files | PVC `<release>-object-store-pvc` | Copy files over to new directory |
| Elasticsearch data | PVC `es-data-<release>-elasticsearch-dina-0` | Rebuild the index from the database, no need to copy it over. |
| Elasticsearch certs | PVC `es-certs-<release>-elasticsearch-dina-0` | Regenerated or reconfigured. |

1. Scale the old deployment down so nothing is written during the copy. Keep `dina-db` running, it is 
needed for the dump:

```bash
oc scale deploy --all --replicas=0
oc scale sts dina-helm-elasticsearch-dina --replicas=0
```

2. Dump the database with `pg_dumpall` (see [Restore Database Dump](#restore-database-dump-and-reset-user-credentials)), 
then scale `dina-db` down too:

```bash
oc exec dina-helm-dina-db-0 -- pg_dumpall -U pguser > dina_backup.sql
oc scale sts dina-helm-dina-db --replicas=0
```

3. Create the folders in the shared PVC and copy the object store files.

4. When switching an existing release in place, the statefulsets need to be deleted first since their 
`volumeClaimTemplates` cannot be changed. Their old PVCs are kept:

```bash
oc delete sts dina-helm-dina-db dina-helm-elasticsearch-dina --cascade=orphan
```

When installing into a new namespace instead, copy the old secrets (`dina-db-secret`, `keycloak-db-secret`, 
`keycloak-admin-secret`, `elasticsearch-secret` and every `*-datasource-secret` / `*-liquibase-secret`) into it before 
installing. The restored database keeps the old passwords, so the APIs can't connect if new secrets are generated.

5. Deploy with the OpenShift and restore override files:

```bash
helm upgrade --install dina-helm ./helm -f helm/values.yaml -f helm/openshift.yaml -f helm/restore-db.yaml
```

While `restore_db` is enabled, all deployments stay at 0 replicas. The `db-restore-job` logs will show a few 
`already exists` errors (`database "dina"`, `database "template_postgis"`, `schema "tiger"`, `schema "topology"`), 
these are expected.

6. Once the job is completed, upgrade again without the restore file to start the application:

```bash
helm upgrade dina-helm ./helm -f helm/values.yaml -f helm/openshift.yaml
```

7. Rebuild the Elasticsearch index by using the reindex endpoints. Can be done in the UI as a dina admin.

8. Check the records and file downloads in the UI before deleting the old PVCs. The object store PVC has 
`helm.sh/resource-policy: keep`, so Helm will not delete it.

9. Once determined safe to delete, the old volumes can be deleted in OpenShift.

### Helm Deployment particularities

* DINA modules all have their own init-container to initialize the database
* Passwords are auto-generated by Helm unless they are explicitly provided in `values.yaml`


