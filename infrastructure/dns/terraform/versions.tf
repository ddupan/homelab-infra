terraform {
  required_version = ">= 1.6"
  required_providers {
    powerdns = { source = "mmianl/powerdns", version = "~> 2.5" }
  }
}

# The API key comes from PDNS_API_KEY: .github/scripts/tf.py reads it from
# bao kv/k8s/powerdns.
provider "powerdns" {
  server_url = "http://192.168.10.127:8053"
}
