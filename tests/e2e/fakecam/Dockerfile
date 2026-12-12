# Fake UniFi doorbell for the end-to-end tests: busybox userland + dropbear
# like the real camera, a streamer that reads its rotation through C++-named
# getters in shared libraries, and the model's rot90.c rebuilt for this
# architecture so the real shim source can interpose them here.
# Build context: repository root.
FROM alpine:3.23 AS build
RUN apk add --no-cache gcc musl-dev
COPY tests/e2e/fakecam/src/ /src/
COPY unifi_doorbell_landscape/rotation/models/ /models/
WORKDIR /src
RUN set -eux; \
    mkdir -p /out/usr/lib /out/fakecam /out/bin /out/shim; \
    for v in stock renamed; do \
      def=""; sfx=""; [ "$v" = renamed ] && def="-DRENAMED" && sfx="2"; \
      gcc $def -O2 -fPIC -shared -Wl,-soname,libubnt_encoder$sfx.so -o /out/usr/lib/libubnt_encoder$sfx.so ubnt_encoder.c; \
      gcc $def -O2 -fPIC -shared -Wl,-soname,libubnt_app$sfx.so -o /out/usr/lib/libubnt_app$sfx.so ubnt_app.c \
          -L/out/usr/lib -lubnt_encoder$sfx; \
      gcc -O2 -o /out/fakecam/ubnt_streamer_$v ubnt_streamer.c -L/out/usr/lib -Wl,-rpath-link,/out/usr/lib -lubnt_app$sfx; \
    done; \
    gcc -O2 -o /out/bin/ubnt_ispserver fake_daemon.c; \
    for d in /models/*/; do \
      id="$(basename "$d")"; mkdir -p "/out/shim/$id"; \
      gcc -O2 -fPIC -shared -o "/out/shim/$id/rot90.so" "$d/rot90.c"; \
    done

FROM alpine:3.23
RUN apk add --no-cache dropbear \
 && echo 'ubnt:x:0:0:ubnt:/root:/bin/sh' >> /etc/passwd \
 && echo 'ubnt:!::0:::::' >> /etc/shadow
COPY --from=build /out/ /
COPY tests/e2e/fakecam/rootfs/ /
RUN chmod +x /fakecam/init.sh /fakecam/reboot.sh
EXPOSE 22
CMD ["/fakecam/init.sh"]
