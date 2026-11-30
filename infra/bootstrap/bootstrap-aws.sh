#!/usr/bin/env bash
set -euo pipefail

CONFIG=${WEATHER_CONFIG:-$HOME/.config/weather-forecast/deployment.json}
ADMIN_PROFILE=${AWS_ADMIN_PROFILE:-weather}

die() { echo "error: $*" >&2; exit 1; }
cfg() { jq -er "$@" "$CONFIG"; }
admin() { aws --profile "$ADMIN_PROFILE" "$@"; }

for tool in aws jq; do
  command -v "$tool" >/dev/null || die "$tool is not installed"
done
[[ -f $CONFIG ]] || die "config not found: $CONFIG"

USER_NAME=$(cfg '.bootstrap.aws_terraform_user.name')
PROFILE=$(cfg '.bootstrap.aws_terraform_user.profile')
REGION=$(cfg '.location.aws.region')
POLICY=$(jq -ec '.bootstrap.aws_terraform_user.policy' "$CONFIG")

admin sts get-caller-identity >/dev/null || die "profile $ADMIN_PROFILE does not work, run: aws configure --profile $ADMIN_PROFILE"

echo "user $USER_NAME"
admin iam get-user --user-name "$USER_NAME" >/dev/null 2>&1 ||
  admin iam create-user --user-name "$USER_NAME" >/dev/null

echo "policy $USER_NAME"
admin iam put-user-policy --user-name "$USER_NAME" --policy-name "$USER_NAME" --policy-document "$POLICY"

mapfile -t ATTACHED < <(admin iam list-attached-user-policies --user-name "$USER_NAME" \
  --query 'AttachedPolicies[].PolicyArn' --output text | tr '\t' '\n' | sed '/^$/d')
for policy in "${ATTACHED[@]}"; do
  echo "detach $policy"
  admin iam detach-user-policy --user-name "$USER_NAME" --policy-arn "$policy"
done

if aws --profile "$PROFILE" sts get-caller-identity >/dev/null 2>&1; then
  echo "profile $PROFILE already works"
else
  echo "access key for profile $PROFILE"
  key=$(admin iam create-access-key --user-name "$USER_NAME" --output json)
  aws configure set aws_access_key_id "$(jq -r .AccessKey.AccessKeyId <<<"$key")" --profile "$PROFILE"
  aws configure set aws_secret_access_key "$(jq -r .AccessKey.SecretAccessKey <<<"$key")" --profile "$PROFILE"
  unset key
fi
aws configure set region "$REGION" --profile "$PROFILE"
