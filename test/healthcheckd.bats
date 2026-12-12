#!/usr/bin/env bats

: ${DOCKER:=docker}
: ${PODMAN_IMAGE:=mgoltzsche/podman:latest}

PODMAN_ROOT_DATA_DIR="$BATS_TEST_DIRNAME/../build/test-storage/root"
PODMAN_USER_DATA_DIR="$BATS_TEST_DIRNAME/../build/test-storage/user"

load test_helper.bash

setup_file() {
	mkdir -pm1777 "$PODMAN_USER_DATA_DIR"
}

@test "podman-healthcheckd - marks container with passing healthcheck as healthy (rootful)" {
	skipIfDockerUnavailableAndNotRunAsRoot
	$DOCKER run --rm --privileged --entrypoint /bin/sh -u root:root \
		-v "$PODMAN_ROOT_DATA_DIR:/var/lib/containers/storage" \
		--pull=never "${PODMAN_IMAGE}" \
		-c 'set -e;
			podman rm -f hc-ok >/dev/null 2>&1 || true
			podman run -d --name hc-ok --health-cmd "exit 0" --health-interval 2s --health-retries 3 --health-start-period 1s alpine:3.24 sleep 60
			RUST_LOG=info podman-healthcheckd &
			daemon_pid=$!
			status=starting
			for i in $(seq 1 30); do
				status=$(podman inspect -f "{{.State.Health.Status}}" hc-ok)
				[ "$status" = healthy ] && break
				sleep 1
			done
			podman rm -f hc-ok >/dev/null
			kill $daemon_pid
			( sleep 10; kill -9 $daemon_pid 2>/dev/null || true ) &
			watchdog_pid=$!
			daemon_status=0
			wait $daemon_pid || daemon_status=$?
			kill $watchdog_pid 2>/dev/null || true
			wait $watchdog_pid 2>/dev/null || true
			[ "$daemon_status" = 137 ] && { echo "podman-healthcheckd did not terminate on SIGTERM (force-killed after 10s)" >&2; exit 1; }
			[ "$status" = healthy ]'
}

@test "podman-healthcheckd - marks container with failing healthcheck as unhealthy (rootful)" {
	skipIfDockerUnavailableAndNotRunAsRoot
	$DOCKER run --rm --privileged --entrypoint /bin/sh -u root:root \
		-v "$PODMAN_ROOT_DATA_DIR:/var/lib/containers/storage" \
		--pull=never "${PODMAN_IMAGE}" \
		-c 'set -e;
			podman rm -f hc-bad >/dev/null 2>&1 || true
			podman run -d --name hc-bad --health-cmd "exit 1" --health-interval 2s --health-retries 2 --health-start-period 1s alpine:3.24 sleep 60
			RUST_LOG=info podman-healthcheckd &
			daemon_pid=$!
			status=starting
			for i in $(seq 1 30); do
				status=$(podman inspect -f "{{.State.Health.Status}}" hc-bad)
				[ "$status" = unhealthy ] && break
				sleep 1
			done
			podman rm -f hc-bad >/dev/null
			kill $daemon_pid
			wait $daemon_pid 2>/dev/null || true
			[ "$status" = unhealthy ]'
}

@test "podman-healthcheckd - marks container with passing healthcheck as healthy (rootless)" {
	$DOCKER run --rm --privileged --entrypoint /bin/sh -u podman:podman \
		-v "$PODMAN_USER_DATA_DIR:/podman/.local/share/containers/storage" \
		--pull=never "${PODMAN_IMAGE}" \
		-c 'set -e;
			podman rm -f hc-ok >/dev/null 2>&1 || true
			podman run -d --name hc-ok --health-cmd "exit 0" --health-interval 2s --health-retries 3 --health-start-period 1s alpine:3.24 sleep 60
			RUST_LOG=info podman-healthcheckd &
			daemon_pid=$!
			status=starting
			for i in $(seq 1 30); do
				status=$(podman inspect -f "{{.State.Health.Status}}" hc-ok)
				[ "$status" = healthy ] && break
				sleep 1
			done
			podman rm -f hc-ok >/dev/null
			kill $daemon_pid
			wait $daemon_pid 2>/dev/null || true
			[ "$status" = healthy ]'
}
