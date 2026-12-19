# 大阪只有一个可用域。写死而不查询：数据源的返回变化不该导致实例被替换。
locals {
  availability_domain = "diPX:AP-OSAKA-1-AD-1"
}
