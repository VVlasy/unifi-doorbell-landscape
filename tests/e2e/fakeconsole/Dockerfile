# Fake UniFi OS console for the end-to-end setup-wizard test: SSH as root,
# bash + jq like UniFi OS, the Protect default.json that points to the
# overrides file, and a systemctl that only records what it was asked.
FROM alpine:3.23
RUN apk add --no-cache dropbear bash jq zip
COPY tests/e2e/fakeconsole/rootfs/ /
RUN chmod +x /usr/bin/systemctl /fakeconsole/init.sh
EXPOSE 22
CMD ["/fakeconsole/init.sh"]
