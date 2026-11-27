FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      dnsperf bind9-dnsutils knot-dnsutils iproute2 iputils-ping ca-certificates \
 && rm -rf /var/lib/apt/lists/*
CMD ["sleep", "infinity"]
