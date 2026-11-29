#!/usr/bin/env bash
# Bridges the X11 PRIMARY and CLIPBOARD selections for the exam desktop.
# noVNC/x11vnc set one of them; autocutsel keeps both in sync so Ctrl+Shift+V
# works in every application.
set -u

autocutsel -selection PRIMARY &
primary=$!
autocutsel -selection CLIPBOARD &
clipboard=$!

trap 'kill "$primary" "$clipboard" 2>/dev/null || true' EXIT INT TERM
wait "$primary" "$clipboard"
