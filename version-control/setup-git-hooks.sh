#!/bin/bash

echo "Setting up Git hooks for SRE project..."

# Check if we're in a git repository
if [ ! -d ".git" ]; then
    echo "❌ Not a git repository. Run 'git init' first."
    exit 1
fi

# Create hooks directory if it doesn't exist
mkdir -p .git/hooks

# Copy pre-commit hook
cp version-control/pre-commit-hook.sh .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit

# Create commit-msg hook for conventional commits
cat > .git/hooks/commit-msg << 'EOF'
#!/bin/bash

commit_regex='^(feat|fix|docs|style|refactor|test|chore|perf|ci|build|revert)(\(.+\))?: .{1,50}'

if ! grep -qE "$commit_regex" "$1"; then
    echo "❌ Invalid commit message format!"
    echo "Use: <type>[optional scope]: <description>"
    echo "Types: feat, fix, docs, style, refactor, test, chore, perf, ci, build, revert"
    echo "Example: feat(monitoring): add Prometheus alerts for high CPU usage"
    exit 1
fi

echo "✅ Commit message format validated!"
EOF

chmod +x .git/hooks/commit-msg

# Create post-commit hook for notifications
cat > .git/hooks/post-commit << 'EOF'
#!/bin/bash

echo "📝 Commit $(git rev-parse --short HEAD) created successfully!"
echo "📊 Repository stats:"
echo "   - Total commits: $(git rev-list --all --count)"
echo "   - Files changed: $(git diff-tree --no-commit-id --name-only -r HEAD | wc -l)"
echo "   - Lines added: +$(git diff --shortstat HEAD~1 HEAD | grep -o '[0-9]* insertion' | cut -d' ' -f1)"
echo "   - Lines deleted: -$(git diff --shortstat HEAD~1 HEAD | grep -o '[0-9]* deletion' | cut -d' ' -f1)"
EOF

chmod +x .git/hooks/post-commit

echo "✅ Git hooks installed successfully!"
echo "📋 Hooks installed:"
echo "   - pre-commit: Security and syntax validation"
echo "   - commit-msg: Conventional commit format validation"
echo "   - post-commit: Commit statistics display"