# shellcheck shell=bash
# Kubeconfig and cluster context for the qa-core scripts. Usage: source kube.sh; kube_args <context>; kubectl "${KUBE_ARGS[@]}" ...
# Context "-": no --context, with the kubeconfig of the environment (a pod in the cluster). Empty KUBECONFIG:
# $QA_KUBECONFIG when it exists.
[ -n "${KUBECONFIG:-}" ] || { [ -n "${QA_KUBECONFIG:-}" ] && [ -f "$QA_KUBECONFIG" ] && export KUBECONFIG="$QA_KUBECONFIG"; }
kube_args() { KUBE_ARGS=(); [ "${1:--}" = - ] || KUBE_ARGS=(--context "$1"); }
