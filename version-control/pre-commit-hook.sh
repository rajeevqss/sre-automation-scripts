#!/bin/bash

echo "Running pre-commit checks..."

# Check for sensitive data patterns
if grep -r --include="*.yaml" --include="*.yml" --include="*.json" --include="*.sh" -E "(password|secret|key|token).*=.*['\"][^'\"]{8,}" . ; then
    echo "❌ Potential secrets detected in files!"
    echo "Please review and remove sensitive data before committing."
    exit 1
fi

# Check for large files (>50MB)
large_files=$(find . -type f -size +50M -not -path "./.git/*")
if [ ! -z "$large_files" ]; then
    echo "❌ Large files detected:"
    echo "$large_files"
    echo "Consider using Git LFS for large files."
    exit 1
fi

# Validate YAML files
for file in $(find . -name "*.yaml" -o -name "*.yml"); do
    if ! python3 -c "import yaml; yaml.safe_load(open('$file'))" 2>/dev/null; then
        echo "❌ Invalid YAML syntax in: $file"
        exit 1
    fi
done

# Validate JSON files
for file in $(find . -name "*.json"); do
    if ! python3 -c "import json; json.load(open('$file'))" 2>/dev/null; then
        echo "❌ Invalid JSON syntax in: $file"
        exit 1
    fi
done

echo "✅ All pre-commit checks passed!"
exit 0