FROM ubuntu:26.04

ENV PATH=/home/t3/.local/bin:$PATH

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git openssh-client \
    && rm -rf /var/lib/apt/lists/*

# Agents run whatever they decide on, and the server doesn't remap container root,
# so escaping as root here would mean root on the host. No account on the server
# has this UID, so an escape as this user gets nobody's files either.
# Existing Git worktrees and T3 settings can contain the old absolute path.
RUN useradd --create-home --uid 10001 --shell /bin/bash t3 \
    && install -d -o t3 -g t3 /workspace \
    && mkdir /var/t3 \
    && ln -s /home/t3/.t3 /var/t3/home

COPY --chmod=755 bin/start /usr/local/bin/start-t3
USER t3

EXPOSE 3773

# A real API route: unknown paths such as /health get the web app's HTML and a 200.
HEALTHCHECK --interval=30s --timeout=5s --start-period=4m --start-interval=2s \
    CMD [ "curl", "-fsS", "-o", "/dev/null", "http://127.0.0.1:3773/.well-known/t3/environment" ]

ENTRYPOINT [ "/usr/local/bin/start-t3" ]
# Published ports can't reach the container's loopback, which is t3's default bind.
CMD [ "--host", "0.0.0.0", "--no-browser" ]
