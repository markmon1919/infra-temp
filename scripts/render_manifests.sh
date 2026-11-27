#!/usr/bin/env bash

set -euo pipefail


OUT_DIR=${PWD}/gitops

echo -e "\\n${BOLD}${YEL}Rendering Helm Templates${WHTE}...${RES}"

render_chart() {
  local chart_name="$1"
  local chart_dir=$(realpath ../"${chart_name}/charts")
  local output_path="${OUT_DIR}/${chart_name}"

  echo -e "\\t→ ${LMAG}Rendering chart ${WHTE}: ${ORA}${chart_name}${WHTE}...${RES}"

  if [[ ! -d "${chart_dir}" ]]; then
    echo -e "\\t❌ ${LRED}Chart not found ${WHTE}: ${LYEL}${chart_dir}${RES}"
    return
  fi

  rm -rf "${output_path}"
  mkdir -p "${output_path}"

  local TMP="$(mktemp)"
  local BUF="$(mktemp)"
  # cleanup temp files
  trap 'rm -f "$TMP" "$BUF"' RETURN INT TERM
  local value_args=("-f" "${chart_dir}/values.yaml")

  # secret values
  if [[ -f "${chart_dir}/values-secret.yaml" ]]; then
    value_args+=("-f" "${chart_dir}/values-secret.yaml")
  fi
  #  overlays
  for overlay in dev prod staging local ci; do
    if [[ -f "${chart_dir}/values-${overlay}.yaml" ]]; then
      echo "  → Including overlay: values-${overlay}.yaml"
      value_args+=("-f" "${chart_dir}/values-${overlay}.yaml")
    fi
  done
  
  helm template "${chart_name}" "${chart_dir}" \
      "${value_args[@]}" \
      --include-crds \
      --namespace "${chart_name}" \
      > "${TMP}"

  echo -e "\\t→ ${LCYN}Splitting into ArgoCD manifests${WHTE}...${RES}"

  kind=""
  name=""
  in_metadata="false"

  write_buf() {
    [[ ! -s "$BUF" ]] && return 0

    # Remove trailing whitespace
    sed ${SED_INLINE} -e 's/[[:space:]]*$//' "$BUF"

    local safe_kind="${kind:-unknown}"
    safe_kind=$(echo "$safe_kind" | tr '[:upper:]' '[:lower:]')

    mkdir -p "${output_path}/${safe_kind}"

    [[ -z "$name" ]] && name="unknown"
    local target="${output_path}/${safe_kind}/${name}.yaml"

    {
      echo "---"
      cat "$BUF"
    } > "$target"

    : > "$BUF"
  }

  # yaml split
  while IFS='' read -r line || [[ -n "$line" ]]; do
    # skip NOTES.txt
    if [[ "$line" =~ ^#\ Source:\ .*NOTES\.txt ]]; then
      continue
    fi
    # new yaml
    if [[ "$line" == "---" ]]; then
      write_buf
      kind=""
      name=""
      in_metadata="false"
      continue
    fi
    # detect kind
    if [[ "$line" =~ ^kind: ]]; then
      kind=$(echo "$line" | awk '{print tolower($2)}')
    fi
    # detect metadata block
    if [[ "$line" =~ ^metadata: ]]; then
      in_metadata="true"
      printf "%s\n" "$line" >> "$BUF"
      continue
    fi
    # capture metadata.name inside metadata only once
    if [[ "$in_metadata" == "true" && -z "$name" && "$line" =~ ^[[:space:]]*name: ]]; then
      name=$(echo "$line" | awk '{print $2}' | tr -d '"' )
      in_metadata="false"
    fi

    printf "%s\n" "$line" >> "$BUF"
  done < "${TMP}"
  # flush last doc
  write_buf

  echo -e "\\t✔ Rendered → ${GRE}${output_path}${RES}"
  echo ""
}

# Generate kustomization.yaml
generate_kustom() {
  local chart_name="$1"
  local root_kustomization="${OUT_DIR}/${chart_name}/kustomization.yaml"
  local output_path="${OUT_DIR}/${chart_name}"

  echo -e "\\n${LYEL}Creating root kustomization${WHTE}...${RES}"

  {
  echo "apiVersion: kustomize.config.k8s.io/v1beta1"
  echo "kind: Kustomization"
  echo
  echo "namespace: ${chart_name}"
  echo
  echo "commonLabels:"
  echo "  app.kubernetes.io/managed-by: argocd"
  echo "  app.kubernetes.io/name: ${chart_name}"
  echo
  echo "resources:"

  for dir in "$output_path"/*; do
      [ -d "$dir" ] || continue
      ls "$dir"/*.yaml >/dev/null 2>&1 || continue
      name=$(basename "$dir")
      echo "  - $name"
  done

  } > "$root_kustomization"

  echo -e "\\t✔ ${GRE}Generated ${root_kustomization}${WHTE}...${RES}"

  find "$output_path" -mindepth 1 -maxdepth 1 -type d | while read -r dir; do
      file="$dir/kustomization.yaml"
      echo -e "\\t${BLU}Creating ${LCYN}$file${WHTE}...${RES}"
      {
          echo "apiVersion: kustomize.config.k8s.io/v1beta1"
          echo "kind: Kustomization"
          echo "resources:"
          for y in "$dir"/*.yaml; do
              [ -f "$y" ] || continue
              base=$(basename "$y")
              [ "$base" = "kustomization.yaml" ] && continue
              echo "  - $base"
          done
      } > "$file"
  done

  echo -e "\\t✔ ${ORA}Kustomize Build${WHTE}...${RES}"
  kustomize build $output_path
}

IFS=','
for chart in ${APPS[@]}; do
  render_chart "$chart"
  generate_kustom "$chart"
done

# linting
kubeconform -strict -summary -ignore-missing-schemas \
  -schema-location default \
  -schema-location 'https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/{{.NormalizedKubernetesVersion}}/{{.ResourceKind}}.json' \
  "${OUT_DIR}"

echo -e "\\n${MAG}Running yamllint validation${WHTE}...${RES}"
yamllint -c .yamllint "${OUT_DIR}"

echo -e "\\n${LYEL}Manifests generated ${WHTE}:${RES}"
for manifest in ${APPS[@]}; do
   echo -e "\\t${CYN}${OUT_DIR}/$manifest${RES}"
done

echo ""

