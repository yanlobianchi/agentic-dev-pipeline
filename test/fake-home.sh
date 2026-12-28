# shellcheck shell=bash
# Source this before a test replaces HOME. The python3 of a version manager (asdf, pyenv) is a shim: it reads its version from
# HOME or from a parent folder, so with another HOME it fails in a clone outside the home folder. The real python3 goes first.
_python=$(python3 -c 'import os, sys; print(os.path.dirname(sys.executable))') && export PATH="$_python:$PATH"
