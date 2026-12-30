#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2025-2026 Kaptain contributors (Fred Cooke)
#
# Hook: hook-post-docker-tests
#
# Checks each generated schema against its documents, both ways.
#
# What must be accepted: every src/examples/<document>-*.yaml, where
# <document> is one of the documents the spec defines.
#
# What must be refused: each src/test/refused/<document>-<what>.yq holds one
# yq expression that breaks one thing. It is applied to the document's full
# example, which is known to be accepted, so the one thing it breaks is the
# only reason the result can be refused. An expression that changes nothing
# fails the build, as does a schema with no example or nothing to refuse: a
# schema nothing tests proves nothing.
#
# Runs after token substitution, so ${Version} is resolved in the schemas.
#
# Inputs (provided by build system):
#   OUTPUT_SUB_PATH             - Build output directory
#   DOCKER_PLATFORM             - The platforms built
#   SCHEMA_VALIDATION_COMMAND   - The schema validation plugin
#
# Required tools: yq 4, cmp, find.

set -euo pipefail

DOCUMENTS="report config overview history grid changes timeline use"

SCHEMA_VALIDATION_COMMAND="${SCHEMA_VALIDATION_COMMAND:?SCHEMA_VALIDATION_COMMAND is required - provided by the build}"
OUTPUT_SUB_PATH="${OUTPUT_SUB_PATH:?OUTPUT_SUB_PATH is required}"
DOCKER_PLATFORM="${DOCKER_PLATFORM:-linux/amd64}"

# Multi-platform builds have a context per platform. Their contents are the
# same, so the first will do.
if [[ "${DOCKER_PLATFORM}" == *,* ]]; then
  first_platform="${DOCKER_PLATFORM%%,*}"
  yaml_dir="${OUTPUT_SUB_PATH}/docker-${first_platform//\//-}/substituted/yaml"
else
  yaml_dir="${OUTPUT_SUB_PATH}/docker/substituted/yaml"
fi

work_dir="${OUTPUT_SUB_PATH}/verify-schemas-on-examples"
mkdir -p "${work_dir}"

failures=0

for document in ${DOCUMENTS}; do
  schema_file=$(find "${yaml_dir}" -name "spec-dashboard-kaptain-api-${document}-*.yaml" -type f | head -1)
  if [[ -z "${schema_file}" ]]; then
    echo "ERROR: No ${document} schema found in ${yaml_dir}"
    exit 1
  fi
  echo "${document}: ${schema_file}"

  accepted=0
  for example in src/examples/"${document}"-*.yaml; do
    [[ -f "${example}" ]] || continue
    if "${SCHEMA_VALIDATION_COMMAND}" "${schema_file}" "${example}" > /dev/null 2>&1; then
      echo "  accepted, as it should be: ${example}"
    else
      echo "  ERROR: refused, and should be accepted: ${example}"
      "${SCHEMA_VALIDATION_COMMAND}" "${schema_file}" "${example}" || true
      failures=$((failures + 1))
    fi
    accepted=$((accepted + 1))
  done
  if [[ ${accepted} -eq 0 ]]; then
    echo "  ERROR: no example in src/examples for ${document}"
    failures=$((failures + 1))
  fi

  base="src/examples/${document}-full.yaml"
  unchanged="${work_dir}/${document}-full.yaml"
  yq eval '.' "${base}" > "${unchanged}"

  refused=0
  for expression in src/test/refused/"${document}"-*.yq; do
    [[ -f "${expression}" ]] || continue
    broken="${work_dir}/$(basename "${expression}" .yq).yaml"
    yq eval --from-file "${expression}" "${base}" > "${broken}"
    if cmp -s "${unchanged}" "${broken}"; then
      echo "  ERROR: changes nothing in ${base}: ${expression}"
      failures=$((failures + 1))
    elif "${SCHEMA_VALIDATION_COMMAND}" "${schema_file}" "${broken}" > /dev/null 2>&1; then
      echo "  ERROR: accepted, and should be refused: ${expression} (see ${broken})"
      failures=$((failures + 1))
    else
      echo "  refused, as it should be: ${expression}"
    fi
    refused=$((refused + 1))
  done
  if [[ ${refused} -eq 0 ]]; then
    echo "  ERROR: nothing in src/test/refused for ${document}"
    failures=$((failures + 1))
  fi
  echo ""
done

if [[ ${failures} -gt 0 ]]; then
  echo "${failures} check(s) failed"
  exit 1
fi

echo "Every schema accepts its examples and refuses what it should"
