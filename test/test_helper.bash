#!/bin/bash

skipIfDockerUnavailableAndNotRunAsRoot() {
	if [ "$DOCKER" = podman -a $(id -u) -ne 0 ]; then
		skip "run by unprivileged user and DOCKER=podman"
	fi
}

# ARGS: DOCKER_RUN_OPTS
testPortForwarding() {
	$DOCKER run --rm -i --privileged --entrypoint /bin/sh --pull=never $@ - <<-EOF
		set -ex
		podman pull nginxinc/nginx-unprivileged:1.20-alpine
		podman run -p 8182:8080 --entrypoint=/bin/sh nginxinc/nginx-unprivileged:1.20-alpine -c 'timeout 15 nginx -g "daemon off;"' &
		sleep 5
		wget -O - 127.0.0.1:8182
	EOF
}
