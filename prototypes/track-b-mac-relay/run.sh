#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

swiftc -module-cache-path /tmp/lite-laptop-swift-module-cache MacPointerInjector.swift -o PointerInjector
node server.js
