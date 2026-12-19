# Builds the command and its tests on Linux and leaves an sshd to run the command against.
# The scanner builds this with the repository as the build context and removes the network afterwards;
# the crate has no dependencies, so only the toolchain and the OpenSSH packages come from the network.
FROM rust:1.100.1-bookworm@sha256:e8e9a26557403bec5a37ba8b0c3f57ec0992f984ade7dee820071ab418a86b85
ENV DEBIAN_FRONTEND=noninteractive \
    RUSTFLAGS="-C force-frame-pointers=yes"

# The command runs the system ssh, ssh-add and ssh -G. The server and an account without a password
# are the destination to install keys on; the host keys are made here because there is no network later.
RUN apt-get update && apt-get install -y --no-install-recommends openssh-client openssh-server \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/sshd \
    && ssh-keygen -A \
    && useradd --create-home --shell /bin/sh keyuser \
    && passwd -l keyuser

# scanner contract: the checkout lives inside the image, at /src
COPY . /src
WORKDIR /src

# The build and the tests run as an ordinary user: root ignores file modes, so tests that rely on them fail.
RUN useradd --create-home --shell /bin/sh builder && chown -R builder:builder /src
USER builder

# Debug build with debug info; the binary is /src/target/debug/ssh-copy-id.
RUN CARGO_HOME=/home/builder/.cargo cargo build --locked \
    && CARGO_HOME=/home/builder/.cargo cargo test --locked --no-run

# The tests that need a Docker host are ignored by default and do not run here. A failing test does not
# fail the image.
RUN CARGO_HOME=/home/builder/.cargo cargo test --locked --no-fail-fast \
    || echo "WARNING: cargo test reported failures"

USER root
