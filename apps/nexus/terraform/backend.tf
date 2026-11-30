# 凭据不写入此文件：运行前从 Bao kv/k8s/seaweedfs-s3 取 `terraform` 受限身份导出为 AWS_* 环境变量。
terraform {
  backend "s3" {
    bucket                      = "tfstate"
    key                         = "nexus/terraform.tfstate"
    endpoints                   = { s3 = "https://s3.lab.ddupan.top" }
    region                      = "us-east-1"
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    use_lockfile                = true
  }
}
