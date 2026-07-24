# Copyright (C) 2020 F5 Networks, Inc.
# No part of the software may be reproduced or transmitted in any
# form or by any means, electronic or mechanical, for any purpose,
# without express written permission of F5 Networks, Inc.

#!/bin/bash
set -uo pipefail

# setup for external container configuration in local directory
VOL="$HOME/.flp_spk_volume"
BACKUP_DIR="$HOME/.flp_spk_backup"
RESTORE_DIR="$HOME/.flp_spk_restore"
BACKUP_FILE_NAME="backup"
HOST=$(hostname -f 2>/dev/null || hostname)
f5CertUrl="https://product.apis.f5.com/ee/v1"
F5_ROOT_CERT=""
PROXY_USE_PASS=""
IS_BACKUP_REQUIRED=1
RELEASE_NAME="f5-license-proxy"
flag_reconfig=false
# Default Helm flags array
helm_flags=(
  --timeout "600s"
  --namespace "default"
)

# Default Secret name array
secret_name=(
  flp-jwt-secret
  flp-mtls-secret
  postgresql-mtls-secret
  vault-ssl-secret
)


create_dir () {
  dest_dir=$1
  if [ ! -s "${VOL}/${dest_dir}" ]; then
      mkdir -p "${VOL}/${dest_dir}"
  fi
}

# Function to prompt until a non-empty input is given
get_non_empty_input() {
  local prompt_message="$1"
  local input_value=""
  while [[ -z "$input_value" ]]; do
      read -p "$prompt_message" input_value
  done
  echo "$input_value"
}

# Command Existence Check
check_command() {
  local cmd=$1
  local min_version=$2

  # Helper: Compare versions (returns 0 if $1 >= $2)
  version_ge() {
    [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" == "$2" ]]
  }

  if [[ "$cmd" == "kubectl" ]]; then
    local version_json
    version_json=$(kubectl version --client -o json 2>/dev/null)

    if [[ -z "$version_json" ]]; then
      echo "Error: kubectl not found or unable to get version information. Please install kubectl version 1.29.0 or higher before continuing."
      exit 1
    fi

    local major minor
    major=$(echo "$version_json" | grep -o '"major":[ ]*"[^"]*"' | grep -o '[0-9]\+')
    minor=$(echo "$version_json" | grep -o '"minor":[ ]*"[^"]*"' | grep -o '[0-9]\+')

    if [[ -z "$major" || -z "$minor" ]]; then
      echo "Error: Unable to parse kubectl version. Please verify your kubectl installation."
      exit 1
    fi

    if (( major > 1 )) || { (( major == 1 )) && (( minor >= 29 )); }; then
      echo "✅ kubectl version ${major}.${minor} meets requirements."
    else
      echo "❌ kubectl version ${major}.${minor} does not meet requirements. Please install version 1.29.0 or higher."
      exit 1
    fi

  else
    # Check if command exists
    if ! command -v "$cmd" >/dev/null 2>&1; then
      echo "Error: '$cmd' command not found. Please install it before running this script."
      exit 1
    fi

    if [[ -z "$min_version" ]]; then
      echo "✅ $cmd command found."
      return 0
    fi

    # Get version string with common patterns
    local ver_str=""
    if ver_str=$("$cmd" --version 2>&1); then
      :
    elif ver_str=$("$cmd" -v 2>&1); then
      :
    elif ver_str=$("$cmd" version 2>&1); then
      :
    else
      echo "Warning: Unable to get version for $cmd."
      exit  1
    fi

    local ver_regex='([0-9]+\.[0-9]+(\.[0-9]+)?)'
    if [[ $ver_str =~ $ver_regex ]]; then
      local installed_version="${BASH_REMATCH[1]}"
      # Compare versions
      if version_ge "$installed_version" "$min_version"; then
        echo "✅ $cmd version $installed_version meets minimum requirement $min_version."
      else
        echo "❌ $cmd version $installed_version is less than required $min_version. Please upgrade."
        exit 1
      fi
    else
      echo "Warning: Could not parse version for $cmd from '$ver_str'."
      exit 1
    fi
  fi
}

check_os_version() {
  if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID=$ID
    OS_VERSION_ID=$VERSION_ID
  else
    echo "❌ Cannot detect OS. /etc/os-release not found."
    exit 1
  fi

  case "$OS_ID" in
    ubuntu)
      MAJOR_VERSION=$(echo "$OS_VERSION_ID" | cut -d. -f1)
      if (( MAJOR_VERSION >= 18 )); then
        echo "✅ Ubuntu $OS_VERSION_ID detected — OK"
      else
        echo "❌ Ubuntu version $OS_VERSION_ID is too old. Minimum required: 18.04"
        exit 1
      fi
      ;;
    rhel|centos|rocky|almalinux)
      MAJOR_VERSION=$(echo "$OS_VERSION_ID" | cut -d. -f1)
      if (( MAJOR_VERSION >= 8 )); then
        echo "✅ $PRETTY_NAME detected — OK"
      else
        echo "❌ $PRETTY_NAME is too old. Minimum required: RHEL/CentOS 8"
        exit 1
      fi
      ;;
    *)
      echo "⚠️ Unsupported OS: $OS_ID. This script supports Ubuntu, RHEL, CentOS, Rocky, and AlmaLinux."
      exit 1
      ;;
  esac
}

# Pre-flight Checks for Necessary Tools
pre_flight_checks() {
    echo "🔄 Running prerequisite checks..."
    check_os_version
    check_command tar 1.29
    check_command openssl 1.1.1
    check_command curl 7.58.0
    check_command helm 3.17.1
    check_command kubectl 1.29
    echo "prerequisite checks successful"
}

validate_proxy() {
  local proxy_host="$1"
  local proxy_port="$2"
  local proxy_protocol="$3"
  local proxy_use_pass="${4:-}"
  local proxy_ca_path="${VOL}/proxy/ca.crt"

  echo "🔄 Validating proxy: $proxy_host:$proxy_port..."

  # Construct the curl command based on whether CA Cert is provided
  if [[ "$proxy_protocol" == https ]]; then
    HTTP_STATUS=$(curl "$f5CertUrl" -x "https://$proxy_use_pass$proxy_host:$proxy_port" --proxy-cacert "$proxy_ca_path" -o /dev/null -s -w "%{http_code}")
  else
    HTTP_STATUS=$(curl "$f5CertUrl" -x "http://$proxy_use_pass$proxy_host:$proxy_port" -o /dev/null -s -w "%{http_code}")
  fi
  # Check the HTTP status code
  if [[ "$HTTP_STATUS" -eq 400 ]]; then
    echo "✅ Proxy validation successful."
  else
    echo "❌ Proxy validation failed."
    if [[ "$proxy_protocol" == https ]]; then
      curl "$f5CertUrl" -x "https://$proxy_use_pass$proxy_host:$proxy_port" --proxy-cacert "$proxy_ca_path" -o /dev/null -sS -w "%{http_code}"
    else
      curl "$f5CertUrl" -x "http://$proxy_use_pass$proxy_host:$proxy_port" -o /dev/null -sS -w "%{http_code}"
    fi
    exit 1  # Exit the script if validation fails
  fi
}

proxy_setup() {
  #calling helm chart path input function
  helm_chart_path
  read -p "Do you want to set up a proxy? (Y/N)[N]: " setup_proxy
  # Convert input to lowercase for case-insensitive comparison
  setup_proxy=$(echo "$setup_proxy" | tr '[:upper:]' '[:lower:]')
  if [[ "$setup_proxy" == "y" || "$setup_proxy" == "yes" ]]; then
    helm_flags+=(--set flp.isProxyEnabled="true")
    secret_name+=(flp-secret)
    # Call functions to get valid host and port
    # Get Proxy Input (Ensuring it's not empty)
    PROXY_HOST=$(get_non_empty_input "Enter Proxy Host: ")
    PROXY_PORT=$(get_non_empty_input "Enter Proxy Port: ")
    # Display final configuration
    echo "Proxy Host=$PROXY_HOST, Proxy Port=$PROXY_PORT"

    read -p "Enter Proxy Protocol (http/https)[http]: " PROXY_PROTOCOL
    # Check if the endpoint is HTTPS
    if [[ "$PROXY_PROTOCOL" == https ]]; then
      helm_flags+=(--set flp.isProxyTlsEnabled="true")
      secret_name+=(flp-ssl-secret)
      PROXY_CA_BUNDLE=""
      echo "Proxy ca bundle incase of https:"
      echo "Enter multiple lines (Press enter then ctrl+d to finish):"
      while IFS= read -r line; do
        PROXY_CA_BUNDLE+="$line"$'\n'
      done
      echo # Print a newline
      create_dir proxy
      echo -e "$PROXY_CA_BUNDLE" > "${VOL}/proxy/ca.crt"
    else
      PROXY_PROTOCOL="http"
    fi

    read -p "Enable proxy authentication? (Y/N)[N]: " proxy_auth
    # Convert input to lowercase for case-insensitive comparison
    proxy_auth=$(echo "$proxy_auth" | tr '[:upper:]' '[:lower:]')
    if [[ "$proxy_auth" == "y" || "$proxy_auth" == "yes" ]]; then
      helm_flags+=(--set flp.isProxyAuthEnabled="true")
      read -p "Enter Proxy Username: " PROXY_USERNAME
      read -s -p "Enter Proxy Password: " PROXY_PASSWORD
      echo  # Print a newline after hidden password input
      PROXY_USE_PASS="$PROXY_USERNAME:$PROXY_PASSWORD@"
    fi

    # Call functions to validate the proxy host, port and ca_bundle
    validate_proxy $PROXY_HOST $PROXY_PORT $PROXY_PROTOCOL $PROXY_USE_PASS
  else
      echo "Skipping proxy setup."
  fi

}

proxy_secret() {
  ## Create the secret for Proxy(Endpoint, Username, Password), Proxy-Ca bundle, and, ssl ##
  echo "Create the secret for ${secret_name[*]}"
  if [[ "$setup_proxy" == "y" || "$setup_proxy" == "yes" ]]; then
    if [[ "$proxy_auth" == "y" || "$proxy_auth" == "yes" ]]; then
      kubectl create secret generic flp-secret \
        --from-literal=host=$PROXY_HOST \
        --from-literal=port=$PROXY_PORT \
        --from-literal=protocol=$PROXY_PROTOCOL \
        --from-literal=username=$PROXY_USERNAME \
        --from-literal=password=$PROXY_PASSWORD \
        --dry-run=client -o yaml \
        | kubectl apply -f - \
        >> /var/log/flp-setup.log 2>&1
      kubectl annotate secret flp-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1
    else
      kubectl create secret generic flp-secret \
        --from-literal=host=$PROXY_HOST \
        --from-literal=port=$PROXY_PORT \
        --from-literal=protocol=$PROXY_PROTOCOL \
        --dry-run=client -o yaml \
        | kubectl apply -f - \
        >> /var/log/flp-setup.log 2>&1
      kubectl annotate secret flp-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1
    fi
    if [[ "$PROXY_PROTOCOL" == https ]]; then
      kubectl create secret generic flp-ssl-secret \
        --from-file=ca.crt=${VOL}/proxy/ca.crt \
        --dry-run=client -o yaml \
        | kubectl apply -f - \
        >> /var/log/flp-setup.log 2>&1
      kubectl annotate secret flp-ssl-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1
    fi
  fi

  echo "Secret creation successful"
}

helm_chart_path() {
    max_attempts=3
    attempts=0

    while [[ ${attempts} -lt ${max_attempts} ]]; do
        HELM_CHART_PATH=$(get_non_empty_input "Enter the full HELM Chart.yaml path: ")

        if [[ -f "${HELM_CHART_PATH}/Chart.yaml" ]]; then
            if grep -q "name: f5-license-proxy" "${HELM_CHART_PATH}/Chart.yaml"; then
                echo "✅ Valid f5-license-proxy chart found at: $HELM_CHART_PATH"
                return 0
            else
                attempts=$((attempts + 1))
                echo "❌ Chart.yaml found but it's not the f5-license-proxy chart. Please provide the correct path. Attempts remaining: $((max_attempts - attempts))."
            fi
        else
            attempts=$((attempts + 1))
            echo "❌ Chart.yaml not found in $HELM_CHART_PATH. Please provide the correct path. Attempts remaining: $((max_attempts - attempts))."
        fi
    done

    echo "All attempts exhausted. Exiting."
    exit 1
}
f5UrlsUpdate(){
   helm_status_reconfig --f5UrlsUpdate
   flag_reconfig=true
   helm_chart_path
    read -p "Do you want to update the f5CertUrl, f5Entitlement, f5InitialConfig URL? (Y/N)[N]: " update_url
    # Convert input to lowercase for case-insensitive comparison
    update_url=$(echo "$update_url" | tr '[:upper:]' '[:lower:]')
    if [[ "$update_url" == "y" || "$update_url" == "yes" ]]; then
      f5CertUrl=$(get_non_empty_input "Enter f5CertUrl: ")
      f5EntitlementUrl=$(get_non_empty_input "Enter f5EntitlementUrl: ")
      f5InitialConfigUrl=$(get_non_empty_input "Enter f5InitialConfigUrl: ")
      helm_flags+=(--set flp.f5CertUrl=$f5CertUrl)
      helm_flags+=(--set flp.f5EntitlementUrl=$f5EntitlementUrl)
      helm_flags+=(--set flp.f5InitialConfigUrl=$f5InitialConfigUrl)
    fi
    helm_install
}
backup() {
  local enc_file
  local password password2
  local stamp

  # Set the maximum number of attempts
  max_attempts=3
  attempts=0
  while [[ ${attempts} -lt ${max_attempts} ]]; do
    # Prompt for the initial password
    read -rsp "Encryption password for FLP root certificates backup: " password
    echo

    # Check if the password length is valid
    if [[ ${#password} -lt 8 ]]; then
      ((attempts++))
      echo "Password must be at least 8 characters long. You have $((max_attempts - attempts)) attempts left."
      if [[ ${attempts} -ge ${max_attempts} ]]; then
        echo "Maximum attempts reached for password length. Exiting."
        exit 1
      fi
      continue
    fi
    break  # Exit loop if password is valid
  done

  # Retry for password reentry
  attempts2=0
  while [[ ${attempts2} -lt ${max_attempts} ]]; do
    # Prompt to reenter the password
    read -rsp "Reenter encryption password for FLP root certificates backup: " password2
    echo

    # Check if the passwords match
    if [[ ${password} != "${password2}" ]]; then
      ((attempts2++))
      echo "Passwords do not match. You have $((max_attempts - attempts2)) attempts left."
      if [[ ${attempts2} -ge ${max_attempts} ]]; then
        echo "Maximum attempts reached for password reentry. Exiting."
        exit 1
      fi
      continue
    fi
    echo "Passwords accepted."
    break  # Exit loop if passwords match
  done

  # Backup bundle stamp, e.g. 20220226-215906.
  stamp=$(date +"%Y%m%d-%H%M%S" | sed -r 's/\///g')

  backup_file="${BACKUP_FILE_NAME}.${stamp}"
  backup_tgz=${backup_file}.tgz
  tmp_backup_dir=${BACKUP_DIR}/${backup_file}
  mkdir -p "${tmp_backup_dir}" >> /var/log/flp-setup.log 2>&1

  cp "${VOL}/certificates/root-ca.crt" "${tmp_backup_dir}/"
  cp "${VOL}/certificates/root-ca.key" "${tmp_backup_dir}/"
  cd ${BACKUP_DIR} >> /var/log/flp-setup.log 2>&1

  echo "Creating backup bundle ${backup_tgz}..."
  tar -czf "${backup_tgz}" "${backup_file}" #--force-local
  enc_file=${backup_tgz}.enc

  echo "Encrypting backup bundle..."
  openssl enc -aes-256-cbc -pbkdf2 -pass pass:"${password}" -in "${backup_tgz}" -out "${enc_file}"

  echo "Backup bundle created at ${BACKUP_DIR}/${enc_file}"
  rm -rf "${backup_file}" "${backup_tgz}" >> /var/log/flp-setup.log 2>&1
  cd - >> /var/log/flp-setup.log 2>&1
}

restore() {
  enc_file=$1
  restore_tgz_file=$(basename -- "${enc_file%.enc}")
  restore_tgz_file="${RESTORE_DIR}/${restore_tgz_file}"
  echo "Restoring from backup file ${enc_file}..."
  read -rsp "Enter decryption password: " password
  echo
  echo "Decrypting backup file..."
  attempts=0
  max_attempts=3
  while [[ $attempts -lt $max_attempts ]]; do
    err=$(openssl aes-256-cbc -d -pbkdf2 -pass pass:"${password}" \
      -in "${enc_file}" -out "${restore_tgz_file}" 2>&1 > /dev/null)

    if [[ $? -eq 0 ]]; then
      echo "Decryption successful."
      break
    else
      attempts=$((attempts + 1))
      echo "Failed to decrypt backup file. Potentially incorrect password: ${err}"
      if [[ $attempts -lt $max_attempts ]]; then
        echo "You have $((max_attempts - attempts)) attempts remaining."
        echo "Please re-enter the password."
        # Prompt user for new password (or it could be set as a variable)
        read -sp "Enter password: " password
        echo
      else
        echo "Decryption failed after $max_attempts attempts. Exiting."
        exit 1
      fi
    fi
  done


  echo "Extracting backup to ${RESTORE_DIR}..."
  err=$(tar zxvf "${restore_tgz_file}" -C "${RESTORE_DIR}"  2>&1 > /dev/null) \
    || { echo "${err}"; exit 1; }

    # Infer the name of the extracted directory from the tgz archive.
    restore_extract_dir=${restore_tgz_file%.tgz}
    echo "Extracted directory: ${restore_extract_dir}"

    if [[ ! -d "${restore_extract_dir}" ]]; then
      echo "${restore_extract_dir}: No such directory!"
      exit 1
    fi

    rm -f "${restore_tgz_file}"
    cp ${restore_extract_dir}/root-ca.crt "${VOL}/certificates/root-ca.crt"
    cp ${restore_extract_dir}/root-ca.key "${VOL}/certificates/root-ca.key"

    IS_BACKUP_REQUIRED=0
    rm -rf $restore_extract_dir
    echo "restore successful"
}

create_root_certs() {
  read -p "Do you want to restore FLP root certificates? (Y/N)[N]: " restore_input
  # Convert input to lowercase for case-insensitive comparison
  restore_input=$(echo "$restore_input" | tr '[:upper:]' '[:lower:]')
  if [[ "$restore_input" == "y" || "$restore_input" == "yes" ]]; then
    latest_enc_file=$(ls -t ${RESTORE_DIR}/*.enc 2>/dev/null | head -n 1)
    attempts=0
    max_attempts=3

    while [[ ! -f "${latest_enc_file}" && $attempts -lt $max_attempts ]]; do
      echo "No backup file found. Please copy the encrypted backup file (.enc) into $RESTORE_DIR directory."
      attempts=$((attempts + 1))

      if [[ $attempts -lt $max_attempts ]]; then
        echo "Attempt $attempts of $max_attempts. Press [Enter] when the file is copied, or type 'exit' to quit."
        read user_input

        if [[ "$user_input" == "exit" ]]; then
          echo "Exiting the setup."
          exit 1
        fi
      fi
      latest_enc_file=$(ls -t ${RESTORE_DIR}/*.enc 2>/dev/null | head -n 1)
    done

    if [[ ! -f "${latest_enc_file}" ]]; then
      echo "Backup file was not found after $max_attempts attempts. Exiting."
      exit 1
    else
      restore ${latest_enc_file}
    fi
  else
    ### MTLS for Postgresql and init containers ###
    #### Creating the root CA - flp.ca ###
    # Ideally this would be the intermediate CA from the customer provided cert or the self-signed root CA created using setup service
    echo "Starting MTLS execution - creating root CA"
    openssl req \
      -new \
      -newkey ec:<(openssl ecparam -name prime256v1)  \
      -days 3650 -nodes -x509 \
      -nodes \
      -x509 \
      -subj "/C=US/ST=Washington/L=Seattle/O=F5/emailAddress=flp@f5.com/CN=flp.ca" \
      -keyout "${VOL}/certificates/root-ca.key" \
      -out "${VOL}/certificates/root-ca.crt" \
      > /var/log/flp-setup.log 2>&1
  fi
}

helm_install() {
  local flag_set=false
  if [[ "$flag_reconfig" == "true" ]]; then
          # Check if `--set` exists in helm_flags array
          for flag in "${helm_flags[@]}"; do
              if [[ "$flag" == "--set" ]]; then
                  flag_set=true
                  break
              fi
          done

          if [[ "$flag_set" == "true" ]]; then
            helm_execution
          else
              echo "No changes detected , helm upgrade not required...."
          fi
      else
          helm_execution
      fi
}

helm_execution() {
    ## Install/Upgrade the helm ##
    echo "Install/Upgrade the helm"
    echo "helm upgrade --install f5-license-proxy $HELM_CHART_PATH ${helm_flags[*]}"
    helm_flags+=(--set flp.imagePullSecrets="far-secret")
    helm upgrade --install f5-license-proxy $HELM_CHART_PATH --reuse-values "${helm_flags[@]}"
    helm list
    echo "Install/Upgrade the helm successful"
}

helm_uninstall(){
  echo "Uninstalling helm chart $RELEASE_NAME"
  helm uninstall $RELEASE_NAME >> /var/log/flp-setup.log 2>&1
  echo "Deleting existing PVC ,PV and secrets  for a fresh Helm installation."
  echo "This process may take some time, please be patient..."
  kubectl get pvc -o=jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.labels.helm\.sh/chart}{"\n"}{end}' | grep "$RELEASE_NAME-" | awk '{print $1}' | xargs kubectl delete pvc >> /var/log/flp-setup.log 2>&1
  kubectl get pv -o=jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.labels.helm\.sh/chart}{"\n"}{end}' | grep "$RELEASE_NAME-" | awk '{print $1}' | xargs kubectl delete pv >> /var/log/flp-setup.log 2>&1
  # Delete secrets with the release name annotation
  kubectl get secrets -o=jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.annotations.release-name}{"\n"}{end}' | grep "$RELEASE_NAME" | awk '{print $1}' | xargs -r kubectl delete secret >> /var/log/flp-setup.log 2>&1 && kubectl get secrets -o=jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.labels.helm\.sh/chart}{"\n"}{end}' | grep "$RELEASE_NAME-" | awk '{print $1}' | xargs -r kubectl delete secret >> /var/log/flp-setup.log 2>&1
  if command -v minikube >/dev/null 2>&1; then
    minikube ssh -- "sudo rm -rf /root/.flp_spk_volume"
  fi
}

helm_status(){
  # Use helm list to check if the release exists
  if helm list | grep -q "^$RELEASE_NAME"; then
      echo "⚠️ Warning: Helm release '$RELEASE_NAME' is already running."
      read -p "All data will be lost if you proceed. Do you want to continue? (Y/N)[N]: " helm_input
      # Convert input to lowercase for case-insensitive comparison
      helm_input=$(echo "$helm_input" | tr '[:upper:]' '[:lower:]')
      if [[ "$helm_input" == "y" || "$helm_input" == "yes" ]]; then
        helm_uninstall
      else
        echo "Exiting the setup."
        exit 0
      fi
  fi
}
helm_status_reconfig(){
  # Check if the Helm release exists; if not, perform first setup,
  if ! helm list | grep -q "^$RELEASE_NAME"; then
    echo "Helm release $RELEASE_NAME not found. Run the setup first and then try to execute with $1."
    exit 1
  fi
}

install() {
  helm_status
  # ensure top level volume exists
  rm -rf "${VOL}"
  mkdir "${VOL}"

  echo "🔄 Running setup configuration..."
  JWT_TOKEN=$(get_non_empty_input "Enter JWT Token: ")

  IMAGE_REPOSITORY=$(get_non_empty_input "Enter the image Repository: ")
  IMAGE_REPOSITORY=$(echo "$IMAGE_REPOSITORY" | sed 's/\/\+$//')
  helm_flags+=(--set flp.image.repository="${IMAGE_REPOSITORY}")
  helm_flags+=(--set vault.image.repository="${IMAGE_REPOSITORY}")
  helm_flags+=(--set vaultInit.image.repository="${IMAGE_REPOSITORY}")
  helm_flags+=(--set postgresql.image.repository="${IMAGE_REPOSITORY}")
  # Proxy setup creation
  proxy_setup

  create_dir postgresql/
  create_dir vault/ssl
  create_dir flp
  create_dir certificates
  mkdir -p ${BACKUP_DIR}
  mkdir -p ${RESTORE_DIR}
  chmod -R 777 ${VOL}/postgresql

  # Due to https://github.com/openssl/openssl/issues/10442, if your username has a period in it, openssl certificate
  # generation will fail when using --CAcreateserial because it tries to create the serial file in a non-writable path.
  # To work around this, we generate these certs in a temp directory instead and then move them into the correct place
  TMP=$(mktemp -d 'setupenv_XXXXX')

  # Check if restore is required and then create root certificates accordingly
  create_root_certs

  #### Copying the CA credentials for signing ####
  mkdir -p "${TMP}/postgresql/mtls"
  mkdir -p "${TMP}/flyway"

  cp "${VOL}/certificates/root-ca.crt" "${TMP}/postgresql/mtls/ca.crt"
  cp "${VOL}/certificates/root-ca.crt" "${TMP}/flyway/ca.crt"

  cp "${VOL}/certificates/root-ca.key" "${TMP}/postgresql/mtls/ca.key"
  cp "${VOL}/certificates/root-ca.key" "${TMP}/flyway/ca.key"

  ### Create Postgresql server certificate signed by the root CA ###
  echo "Starting MTLS execution - creating server cert"

  openssl ecparam -out "${TMP}/postgresql/mtls/tls.key" -name prime256v1 -genkey \
    >> /var/log/flp-setup.log 2>&1

  openssl req -new \
    -sha512 \
    -key "${TMP}/postgresql/mtls/tls.key" \
    -out "${TMP}/postgresql/mtls/tls.csr" \
    -subj "/C=US/ST=Washington/L=Seattle/O=F5/emailAddress=flp@f5.com/CN=postgresql" \
    >> /var/log/flp-setup.log 2>&1

  openssl x509 -req \
    -sha512 \
    -in "${TMP}/postgresql/mtls/tls.csr" \
    -CA "${TMP}/postgresql/mtls/ca.crt" \
    -CAkey "${TMP}/postgresql/mtls/ca.key" \
    -CAcreateserial \
    -out "${TMP}/postgresql/mtls/tls.crt" \
    -days 3650 \
    -extfile <(printf "subjectAltName=DNS:postgresql,DNS:localhost,DNS:${HOST}") \
    >> /var/log/flp-setup.log 2>&1
  mv "${TMP}/postgresql/mtls" "${VOL}/postgresql"
  rm -rf "${TMP}"

  ### End MTLS

  echo "Starting vault execution - creating server cert"

  #### Copying the CA credentials for signing ####
  cp "${VOL}/certificates/root-ca.crt" "${VOL}/vault/ssl/ca.crt"
  cp "${VOL}/certificates/root-ca.key" "${VOL}/vault/ssl/ca.key"

  ### CREATE VAULT server certificate/key pair and update config ###
  # Certificates and keys are based on the following configuration for development purpose only.
  # [ req ]
  # default_bits        = 8192
  # prompt              = no
  # encrypt_key         = no
  # default_md          = sha512
  # distinguished_name  = dn
  #
  # [ dn ]
  # countryName         = US
  # stateOrProvinceName = Washington
  # localityName        = Seattle
  # organizationName    = F5
  # emailAddress        = flp@f5.com
  # commonName          = vault.f5.com

  openssl genrsa -out "${VOL}/vault/ssl/tls.key" 8192 >> /var/log/flp-setup.log 2>&1

  openssl req \
    -newkey rsa:8192 \
    -sha512 \
    -nodes \
    -out "${VOL}/vault/ssl/tls.csr" \
    -key "${VOL}/vault/ssl/tls.key" \
    -subj "/C=US/ST=Washington/L=Seattle/O=F5/emailAddress=flp@f5.com/CN=vault" \
    >> /var/log/flp-setup.log 2>&1

  openssl x509 \
    -req \
    -sha512 \
    -days 3650 \
    -in "${VOL}/vault/ssl/tls.csr" \
    -CA "${VOL}/vault/ssl/ca.crt" \
    -CAkey "${VOL}/vault/ssl/ca.key"\
    -set_serial 01 \
    -out "${VOL}/vault/ssl/tls.crt" \
    -extfile <(printf "subjectAltName=DNS:vault,DNS:localhost,DNS:vault-postgresql-service,DNS:${HOST}") \
    >> /var/log/flp-setup.log 2>&1
  ### END VAULT ###

  cp "${VOL}/certificates/root-ca.crt" "${VOL}/flp/ca.crt"
  cp "${VOL}/certificates/root-ca.key" "${VOL}/flp/ca.key"

  openssl genrsa -out "${VOL}/flp/tls.key" 8192 >> /var/log/flp-setup.log 2>&1
  openssl req \
    -newkey rsa:8192 \
    -sha512 \
    -nodes \
    -out "${VOL}/flp/tls.csr" \
    -key "${VOL}/flp/tls.key" \
    -subj "/C=US/ST=Washington/L=Seattle/O=F5/emailAddress=flp@f5.com/CN=flp" \
    >> /var/log/flp-setup.log 2>&1

  openssl x509 \
    -req \
    -sha512 \
    -days 3650 \
    -in "${VOL}/flp/tls.csr" \
    -CA "${VOL}/flp/ca.crt" \
    -CAkey "${VOL}/flp/ca.key"\
    -set_serial 01 \
    -out "${VOL}/flp/tls.crt" \
    -extfile <(printf "subjectAltName=DNS:flp,DNS:localhost,DNS:${HOST}") \
    >> /var/log/flp-setup.log 2>&1

  chmod -R 0777 "${VOL}/postgresql/mtls/"
  chmod -R 0777 "${VOL}/flp/"
  echo "Environment preparation successful"

  ## Create the secret for Proxy(Endpoint, Username, Password), Proxy-Ca bundle, flp, postgresql and ssl ##
  proxy_secret

  kubectl create secret generic flp-jwt-secret \
   --from-literal=jwt_secret=$JWT_TOKEN \
   --dry-run=client -o yaml \
   | kubectl apply -f - \
   >> /var/log/flp-setup.log 2>&1
  kubectl annotate secret flp-jwt-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1

  kubectl create secret generic flp-mtls-secret \
    --from-file=ca.crt=${VOL}/flp/ca.crt \
    --from-file=tls.crt=${VOL}/flp/tls.crt \
    --from-file=tls.key=${VOL}/flp/tls.key \
    --dry-run=client -o yaml \
    | kubectl apply -f - \
    >> /var/log/flp-setup.log 2>&1
  kubectl annotate secret flp-mtls-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1

  kubectl create secret generic postgresql-mtls-secret \
    --from-file=ca.crt=${VOL}/postgresql/mtls/ca.crt \
    --from-file=tls.crt=${VOL}/postgresql/mtls/tls.crt \
    --from-file=tls.key=${VOL}/postgresql/mtls/tls.key \
    --dry-run=client -o yaml \
    | kubectl apply -f - \
    >> /var/log/flp-setup.log 2>&1
  kubectl annotate secret postgresql-mtls-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1

  kubectl create secret generic vault-ssl-secret \
    --from-file=ca.crt=${VOL}/vault/ssl/ca.crt \
    --from-file=tls.crt=${VOL}/vault/ssl/tls.crt \
    --from-file=tls.key=${VOL}/vault/ssl/tls.key \
    --dry-run=client -o yaml \
    | kubectl apply -f - \
    >> /var/log/flp-setup.log 2>&1
  kubectl annotate secret vault-ssl-secret release-name=$RELEASE_NAME --overwrite >> /var/log/flp-setup.log 2>&1

  # Create backup of root certs
  if [[ $IS_BACKUP_REQUIRED -eq 1 ]]; then
    echo "Creating backup of FLP root certificates"
    backup
  fi
  # Remove the $HOME/.flp_spk_volume directory after secret creation #
  rm -rf "${VOL}"
}

printCa() {
  secretName="flp-mtls-secret"
  # Check if the vault-ssl-secret exists in the namespace
  kubectl get secret "$secretName" >> /var/log/flp-setup.log 2>&1

  if [ $? -eq 0 ]; then
    echo "Secret '$secretName' exists." >> /var/log/flp-setup.log 2>&1

    # Get the CA certificate (ca.crt) from the secret and decode it from Base64
    CA_CERT=$(kubectl get secret "$secretName"  -o jsonpath='{.data.ca\.crt}')

    if [ -n "$CA_CERT" ]; then
      echo "CA certificate found, decoding from Base64..." >> /var/log/flp-setup.log 2>&1

      # Decode the Base64-encoded certificate and print the decoded result
      echo "#####printing root-ca certificate"
      echo "$CA_CERT" | base64 -d
    else
      echo "Error: ca.crt data not found in the secret."
      exit 1
    fi
  else
    echo "Error: Secret '$secretName' not found , execute the setup script first then try to print ca cert."
    exit 1
  fi
}

reconfig() {
  echo "🔄 Running setup reconfiguration..."
  helm_status_reconfig --reconfig
  # Proxy setup and secret creation
  flag_reconfig=true
  proxy_setup
  proxy_secret
  helm_install
}

# Default action when no options are passed
fix_vault_permissions() {
    echo "Fixing vault directory permissions for vault user (uid=100, gid=1000)..."
    local vault_data_dir="${VOL}/vault/data"
    local vault_client_dir="${VOL}/vault/ssl/llm"
    mkdir -p "$vault_data_dir" "$vault_client_dir"
    chown -R 100:1000 "$vault_data_dir"
    chown -R 100:1000 "$vault_client_dir"
    chmod -R 775 "$vault_data_dir"
    chmod -R 775 "$vault_client_dir"
    echo "✅ Vault directory permissions fixed."
}

default_action() {
    pre_flight_checks
    install
    helm_install
    fix_vault_permissions
    printCa
}

# Function to print the usage guide
print_usage() {
    echo "Usage: setup [OPTIONS]"
    echo "Following options are available post setup:"
    echo "  --print-ca     Print the FLP root Certificate."
    echo "  --reconfig     Reconfigure F5 proxy "
    echo "  --f5UrlsUpdate update the f5CertUrl, f5Entitlement, f5InitialConfig URL"
    echo "  -h, --help     Show this help message and exit."
}



############################################################################
##************************************************************************##
# script start
# Check if the script is being run as root
if [[ $EUID -ne 0 ]]; then
  echo "This script must be run as root or with sudo."
  exit 1
fi

# Check for command-line arguments
if [[ $# -eq 0 ]]; then
    default_action
    exit 0
fi

# Parse command-line arguments
case "$1" in
  --print-ca)
    printCa
    exit 0
    ;;
  --reconfig)
    secret_name=()    # set flag to empty
    reconfig
    ;;
  --f5UrlsUpdate)
      f5UrlsUpdate
      ;;
  -h|--help)
    print_usage
    exit 0
    ;;
  *)
    echo "Error: Unknown option '$1'."
    print_usage
    exit 1
    ;;
esac
