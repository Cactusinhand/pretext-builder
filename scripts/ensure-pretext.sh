#!/usr/bin/env bash
# Ensure @chenglou/pretext is installed in the current project.
# Detects package manager, creates package.json if missing, installs the dep.
set -euo pipefail

PKG="@chenglou/pretext"

# --- Already installed? ---
if [ -f node_modules/.package-lock.json ] 2>/dev/null || [ -d node_modules/$PKG ] 2>/dev/null; then
  if [ -d "node_modules/$PKG" ]; then
    echo "✓ $PKG already installed"
    exit 0
  fi
fi

# --- Detect package manager ---
detect_pm() {
  if [ -f bun.lockb ] || [ -f bun.lock ]; then echo "bun"
  elif [ -f pnpm-lock.yaml ]; then echo "pnpm"
  elif [ -f yarn.lock ]; then echo "yarn"
  elif [ -f package-lock.json ]; then echo "npm"
  elif command -v bun &>/dev/null; then echo "bun"
  elif command -v pnpm &>/dev/null; then echo "pnpm"
  elif command -v yarn &>/dev/null; then echo "yarn"
  elif command -v npm &>/dev/null; then echo "npm"
  else
    echo ""
  fi
}

PM=$(detect_pm)
if [ -z "$PM" ]; then
  echo "✗ No package manager found (bun/pnpm/yarn/npm). Install one first."
  exit 1
fi

# --- Create package.json if missing ---
if [ ! -f package.json ]; then
  echo "→ No package.json found, creating one..."
  case "$PM" in
    bun)  bun init -y 2>/dev/null || echo '{"name":"project","type":"module","dependencies":{}}' > package.json ;;
    pnpm) pnpm init 2>/dev/null || echo '{"name":"project","type":"module","dependencies":{}}' > package.json ;;
    yarn) yarn init -y 2>/dev/null || echo '{"name":"project","type":"module","dependencies":{}}' > package.json ;;
    npm)  npm init -y 2>/dev/null || echo '{"name":"project","type":"module","dependencies":{}}' > package.json ;;
  esac
  echo "  ✓ package.json created"
fi

# --- Check if already in dependencies ---
if command -v node &>/dev/null; then
  IN_DEPS=$(node -e "
    const pkg = require('./package.json');
    const deps = {...(pkg.dependencies||{}), ...(pkg.devDependencies||{})};
    console.log(deps['$PKG'] ? 'yes' : 'no');
  " 2>/dev/null || echo "no")
else
  IN_DEPS="no"
fi

if [ "$IN_DEPS" = "yes" ] && [ -d "node_modules/$PKG" ]; then
  echo "✓ $PKG already in dependencies and installed"
  exit 0
fi

# --- Install ---
echo "→ Installing $PKG with $PM..."
case "$PM" in
  bun)  bun add "$PKG" ;;
  pnpm) pnpm add "$PKG" ;;
  yarn) yarn add "$PKG" ;;
  npm)  npm install "$PKG" ;;
esac

echo "✓ $PKG installed successfully"
