#!/bin/bash

# GitHub/GitLab branch protection setup script for SRE repositories

set -e

REPO_NAME=""
GITHUB_TOKEN=""
PROTECTION_RULES="true"

usage() {
    echo "Usage: $0 -r REPO_NAME -t GITHUB_TOKEN [options]"
    echo "Options:"
    echo "  -r, --repo      Repository name (e.g., 'myorg/sre-scripts')"
    echo "  -t, --token     GitHub personal access token"
    echo "  -h, --help      Show this help message"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case $1 in
        -r|--repo)
            REPO_NAME="$2"
            shift 2
            ;;
        -t|--token)
            GITHUB_TOKEN="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Unknown option: $1"
            usage
            ;;
    esac
done

if [[ -z "$REPO_NAME" || -z "$GITHUB_TOKEN" ]]; then
    echo "❌ Repository name and GitHub token are required"
    usage
fi

echo "🔒 Setting up branch protection for $REPO_NAME..."

# Main branch protection
curl -X PUT \
  -H "Authorization: token $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github.v3+json" \
  https://api.github.com/repos/$REPO_NAME/branches/main/protection \
  -d '{
    "required_status_checks": {
      "strict": true,
      "contexts": [
        "ci/security-scan",
        "ci/lint",
        "ci/test",
        "ci/build"
      ]
    },
    "enforce_admins": true,
    "required_pull_request_reviews": {
      "required_approving_review_count": 2,
      "dismiss_stale_reviews": true,
      "require_code_owner_reviews": true,
      "require_last_push_approval": true
    },
    "restrictions": null,
    "allow_force_pushes": false,
    "allow_deletions": false,
    "block_creations": false,
    "required_conversation_resolution": true
  }'

echo "✅ Branch protection configured for main branch"

# Production branch protection (if exists)
curl -X PUT \
  -H "Authorization: token $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github.v3+json" \
  https://api.github.com/repos/$REPO_NAME/branches/production/protection \
  -d '{
    "required_status_checks": {
      "strict": true,
      "contexts": [
        "ci/security-scan",
        "ci/lint", 
        "ci/test",
        "ci/build",
        "ci/integration-test"
      ]
    },
    "enforce_admins": true,
    "required_pull_request_reviews": {
      "required_approving_review_count": 3,
      "dismiss_stale_reviews": true,
      "require_code_owner_reviews": true,
      "require_last_push_approval": true
    },
    "restrictions": {
      "users": [],
      "teams": ["sre-team", "security-team"]
    },
    "allow_force_pushes": false,
    "allow_deletions": false
  }' 2>/dev/null || echo "ℹ️  Production branch not found (optional)"

echo "🎯 Branch protection setup completed!"
echo "📋 Protection rules applied:"
echo "   ✓ Required status checks"
echo "   ✓ Required PR reviews (2+ approvals)"
echo "   ✓ Dismiss stale reviews"
echo "   ✓ Require code owner reviews"
echo "   ✓ No force pushes or deletions"
echo "   ✓ Conversation resolution required"