## f5-license-proxy Helm Chart

This chart deploys vault,postgresql and llm container in a single pod.

## Software Prerequisites
* k3s version v1.31.5+k3s1 or latest
* Helm v3.10.0 (Also compatible to Helm 3.x.+)
## Get Repo

```shell
helm repo add f5-cpcl-helm https://artifactory.f5net.com/artifactory/f5-cpcl-helm
helm repo update

```

## Install 
To install the  chart using Helm repo
```shell
helm install f5-license-proxy  https://sea-artifactory.olympus.f5net.com:443/artifactory/f5-cpcl-helm/f5-license-manager/f5-license-manager-1.29.0-0.8.14.tgz
```

To install the chart using the local package
```shell
helm install f5-license-proxy [CHART_NAME.tgz]
```

## DEV Testing
```shell

Set helm chart path to FLP_HELM_CHART_PATH env
export FLM_HELM_CHART_PATH=$HOME/llm/f5-license-proxy/deployment/helm/f5-license-proxy

execute setup.sh script for secrets,pvc,pv creation and helm installation
  ./llm/f5-license-manage/test/setup.sh

 To uninstall Helm chart execut below script
  ./llm/f5-license-manage/test/uninstall.sh
 
```

## Uninstall Chart
```shell
helm uninstall f5-license-proxy
```

**Note**: The PV and PVC for the f5-license-proxy storage will not be deleted and will become orphaned in order to
allow for uninstall and reinstall without losing data. It can be manually deleted with the following command to start from a clean slate:
```shell
kubectl delete pvc postgreql-data-pvc
kubectl delete pvc vault-data-pv
kubectl delete pvc flp-vault-client-pvc
kubectl delete pv postgreql-data-pv
kubectl delete pv vault-data-pv
kubectl delete pv flp-vault-client-pv
rm -rf ${HOME}/.flp_spk_volume
```

## Upgrade Chart
```shell
helm upgrade --install [RELEASE_NAME] [CHART_PACKAGE.tgz]
```
