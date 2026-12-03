# Lets GitHub Actions log in to AWS WITHOUT stored access keys (OIDC).
#
# 1. GitHub signs a short-lived token for each workflow run, e.g.
#      "repo:Ali-Ajmal/My-Todo-APP:environment:dev"
# 2. AWS trusts tokens signed by GitHub (the OIDC provider below).
# 3. The role says WHICH tokens may use it and WHAT they may do.
# 4. The workflow trades the token for temporary keys that expire within an hour.

variable "github_repo" {
  # GitHub's token identifies the repo as  <owner>@<owner-id>/<repo>@<repo-id>.
  # The numeric IDs never change and are never reused, so even if the account or repo
  # were renamed and the old name re-registered by someone else, their tokens wouldn't match.
  # To find them: the "Show OIDC token claims" step in CI prints the full "sub".
  description = "GitHub repository allowed to use the CI role, as it appears in the OIDC sub claim. Case-sensitive."
  type        = string
  default     = "Ali-Ajmal@126797433/My-Todo-APP@1480938882"
}

# "AWS, trust tokens issued by GitHub Actions." One per AWS account.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"] # the token must be meant for AWS STS
}

# The role GitHub Actions assumes.
resource "aws_iam_role" "github_actions" {
  name        = "todo-app-github-actions"
  description = "Assumed by GitHub Actions (OIDC) to run Terraform for todo-app"

  # TRUST policy: who may assume this role.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        # Only these situations in YOUR repo. A fork, another repo, or a random
        # branch gets "access denied". The "sub" claim GitHub sends looks like:
        #   pull_request           -> repo:Ali-Ajmal@126797433/My-Todo-APP@1480938882:pull_request
        #   job with environment   -> repo:Ali-Ajmal@126797433/My-Todo-APP@1480938882:environment:dev
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_repo}:pull_request",
            "repo:${var.github_repo}:environment:dev",
            "repo:${var.github_repo}:environment:prod",
          ]
        }
      }
    }]
  })
}

# PERMISSIONS, part 1: create/delete VPCs, subnets, security groups, instances,
# key pairs and Elastic IPs (all of these are EC2 APIs).
resource "aws_iam_role_policy_attachment" "ec2" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
}

# PERMISSIONS, part 2: read/write Terraform state, and nothing else in S3.
# DeleteObject is needed because the state lock is a file that is removed after each run.
resource "aws_iam_role_policy" "tfstate" {
  name = "terraform-state"
  role = aws_iam_role.github_actions.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.tfstate.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.tfstate.arn}/todo-app/*"
      },
    ]
  })
}

output "github_actions_role_arn" {
  description = "Put this in the GitHub repo variable AWS_ROLE_ARN"
  value       = aws_iam_role.github_actions.arn
}
