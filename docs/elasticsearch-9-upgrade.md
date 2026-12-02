# Elasticsearch 9 upgrade

`dina-base-api` now uses the Elasticsearch 9 Java client (9.2.8). Existing data has to be upgraded in two steps:

**8.18.x → 8.19.x → 9.2.8**

This repository is set to **8.19.8** (step 1). Step 2 is a manual change.

## Why two steps

Elasticsearch refuses to start a 9.x node on data last written by a version before 8.19.0. Booting 9.2.8 on an 8.18.8
data volume fails with:

```
fatal exception while booting Elasticsearch
java.lang.IllegalStateException: cannot upgrade a node from version [8.18.8] directly to version [9.2.8], upgrade to version [8.19.0] first.
        at org.elasticsearch.server@9.2.8/org.elasticsearch.env.NodeMetadata.verifyUpgradeToCurrentVersion(NodeMetadata.java:122)
        ...
ERROR: Elasticsearch died while starting up, with exit code 1
```

A new install with an empty data volume can start directly on 9.2.8.

## Before you start

Elasticsearch does not support downgrades. Back up the `elasticsearch-data` volume if you may need to go back.

## Docker Compose

### Step 1: upgrade to 8.19.8

`elasticsearch/Dockerfile` and `docker-compose.local.yml` are already set to 8.19.8.

```shell
./start_stop_dina.sh up -d --build elasticsearch-dina
```

Wait for the existing indices to recover before continuing. Elasticsearch must have started on 8.19.x at least once.

### Step 2: upgrade to 9.2.8

1. Stop the container:
```shell
./start_stop_dina.sh stop elasticsearch-dina
```
2. In `elasticsearch/Dockerfile`, uncomment the `9.2.8` `FROM` line and remove the `8.19.8` one.
3. In `docker-compose.local.yml`, uncomment the `elasticsearch_icu:9.2.8` image line and remove the `8.19.8` one.
4. Rebuild and start:
```shell
./start_stop_dina.sh up -d --build elasticsearch-dina
```

### Step 3: restart the search services

```shell
./start_stop_dina.sh up -d --force-recreate search-ws search-cli
```

Then check that search and mapping requests work.

## Helm

`helm/values.yaml` follows the same order: deploy with `elasticsearchdina.image.tag` at `8.19.8`, wait for the indices to
recover, then set it to `9.2.8` and deploy again. The steps above were only tested with Docker Compose.
