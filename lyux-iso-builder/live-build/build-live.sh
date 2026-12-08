#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
lb clean
lb config
lb build
