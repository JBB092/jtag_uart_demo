# Simulation environment for the JTAG UART demo: Verilator + cocotb.
# Build from the repository root with: make docker_build

ARG UBUNTU_VERSION=24.04
ARG VERILATOR_VERSION=v5.044

# ---------------------------------------------------------------------------
# Stage 1: build Verilator from source (the Ubuntu package is too old for
# cocotb 2.x, which needs Verilator 5.036 or newer).
# ---------------------------------------------------------------------------
FROM ubuntu:${UBUNTU_VERSION} AS verilator-build

ARG VERILATOR_VERSION
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        autoconf \
        bison \
        ca-certificates \
        flex \
        g++ \
        git \
        help2man \
        libfl-dev \
        make \
        perl \
        python3 \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch ${VERILATOR_VERSION} \
        https://github.com/verilator/verilator.git /src/verilator

WORKDIR /src/verilator
RUN autoconf \
    && ./configure --prefix=/opt/verilator \
    && make -j"$(nproc)" \
    && make install

# ---------------------------------------------------------------------------
# Stage 2: runtime image with Verilator, a C++ toolchain and cocotb.
# ---------------------------------------------------------------------------
FROM ubuntu:${UBUNTU_VERSION}

ARG VERILATOR_VERSION
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        ccache \
        g++ \
        git \
        libfl2 \
        make \
        perl \
        python3 \
        python3-dev \
        python3-venv \
        zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=verilator-build /opt/verilator /opt/verilator

COPY requirements-sim.txt /tmp/requirements-sim.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements-sim.txt \
    && rm /tmp/requirements-sim.txt

ENV PATH=/opt/venv/bin:/opt/verilator/bin:${PATH}

LABEL org.opencontainers.image.title="jtag_uart_demo_sim" \
      org.opencontainers.image.description="Verilator and cocotb for the JTAG UART demo" \
      verilator.version="${VERILATOR_VERSION}"

WORKDIR /work
CMD ["bash"]
