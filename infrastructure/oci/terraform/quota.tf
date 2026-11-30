# A1 4/24 不是笔误：减半传闻说新账户只剩 2/12，但本账户（PAYG）2026-11 实测 1528 OCPU·h / 9171 GB·h
# 越过新规则的 1500/9000 月度池后 A1 费用仍为 0（#79 探针，Usage API 按 skuName 按天核对）。
# 改小前先想清楚：这个 quota 是唯一防止误开付费 A1 的闸门。
resource "oci_limits_quota" "free_tier_quota" {
  compartment_id = var.compartment_ocid
  description    = "Enforce Always Free tier compliance for compute and storage."
  name           = "always-free-tier-quota"
  statements     = ["set compute-core quota standard-a1-core-count to 4 in tenancy", "set compute-memory quota standard-a1-memory-count to 24 in tenancy", "set block-storage quota volume-count to 10 in tenancy", "set block-storage quota total-storage-gb to 200 in tenancy"]
}

