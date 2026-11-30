# secret key 会进入 tfstate。
locals {
  techdocs_users = {
    # SeaweedFS rejects "s3:Delete*" (MalformedPolicyDocument); Get*/Put*/List*
    # wildcards are accepted.
    publisher = ["s3:Get*", "s3:Put*", "s3:DeleteObject", "s3:List*"]
    reader    = ["s3:Get*", "s3:List*"]
  }
}

resource "aws_iam_user" "techdocs" {
  for_each = local.techdocs_users
  name     = "techdocs-${each.key}"
}

resource "aws_iam_user_policy" "techdocs" {
  for_each = local.techdocs_users
  name     = "techdocs-${each.key}"
  user     = aws_iam_user.techdocs[each.key].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = each.value
      Resource = [
        aws_s3_bucket.this["techdocs"].arn,
        "${aws_s3_bucket.this["techdocs"].arn}/*",
      ]
    }]
  })
}

resource "aws_iam_access_key" "techdocs" {
  for_each = local.techdocs_users
  user     = aws_iam_user.techdocs[each.key].name
}

resource "vault_kv_secret_v2" "techdocs" {
  for_each = local.techdocs_users
  mount    = "kv"
  name     = "k8s/techdocs-s3-${each.key}"
  data_json = jsonencode({
    access_key = aws_iam_access_key.techdocs[each.key].id
    secret_key = aws_iam_access_key.techdocs[each.key].secret
  })
}
