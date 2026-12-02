# Upgrade in steps: 8.18.x -> 8.19.x -> 9.2.8. Elasticsearch 9 won't start on data last written before 8.19.0.
# See docs/elasticsearch-9-upgrade.md
# FROM docker.elastic.co/elasticsearch/elasticsearch:9.2.8
FROM docker.elastic.co/elasticsearch/elasticsearch:8.19.8

RUN /usr/share/elasticsearch/bin/elasticsearch-plugin install analysis-icu
RUN mkdir /usr/share/elasticsearch/config/certs

COPY entrypoint.sh /usr/local/bin/
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
