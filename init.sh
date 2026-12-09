#!/usr/bin/env bash
# Initializes a Node.js + TypeScript project with ESLint (flat config), Prettier,
# Husky (v9) and lint-staged. Run it from an EMPTY project folder.
set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

step() { echo -e "${GREEN}✅ $1${NC}"; }
fail() { echo -e "${RED}❌ $1${NC}" >&2; exit 1; }

echo -e "${BLUE}🚀 Starting Node.js with TypeScript project setup...${NC}"

# ---------------------------------------------------------------
# Pre-flight checks
# ---------------------------------------------------------------
command -v node >/dev/null || fail "Node.js is not installed"
command -v npm  >/dev/null || fail "npm is not installed"
command -v git  >/dev/null || fail "git is not installed"

NODE_MAJOR=$(node -p "process.versions.node.split('.')[0]")
[ "$NODE_MAJOR" -ge 22 ] || fail "Node >= 22 required (found $(node -v))"

[ ! -f package.json ] || fail "package.json already exists. Run this in an empty folder."

GIT_NAME=$(git config --get user.name || true)
GIT_EMAIL=$(git config --get user.email || true)
if [ -z "$GIT_NAME" ] || [ -z "$GIT_EMAIL" ]; then
  fail "Git user.name or user.email are not configured"
fi

# ---------------------------------------------------------------
# Project + Git
# ---------------------------------------------------------------
step "Initializing Node.js project"
npm init -y >/dev/null

step "Initializing Git repository"
git init -q

step "Creating .gitignore"
cat > .gitignore << 'EOF'
# Dependencies
node_modules/
npm-debug.log*
yarn-debug.log*
yarn-error.log*

# Build output
dist/
build/
*.tsbuildinfo

# Environment variables
.env
.env.local
.env.*.local

# IDE - VSCode
.vscode/*
!.vscode/settings.json
!.vscode/tasks.json
!.vscode/launch.json
!.vscode/extensions.json

# System files
.DS_Store
Thumbs.db

# Logs
logs
*.log

# Coverage
coverage/

# Caches
.npm
.eslintcache
.node_repl_history

# Output of 'npm pack'
*.tgz
EOF

step "Creating README.md"
echo "# $(basename "$PWD")" > README.md

step "Creating LICENSE"
cat > LICENSE << EOF
MIT License

Copyright (c) $(date +%Y) $GIT_NAME

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
EOF

# ---------------------------------------------------------------
# package.json fields (set early so eslint.config.js is read as ESM)
# ---------------------------------------------------------------
step "Configuring package.json"
npm pkg set type="module"
npm pkg set private=true
npm pkg set license="MIT"
npm pkg delete description
npm pkg set author="$GIT_NAME <$GIT_EMAIL>"
npm pkg set engines.node=">=22.0.0"
npm pkg delete main
npm pkg set exports="./dist/index.js"

# ---------------------------------------------------------------
# Dependencies
# TypeScript is pinned below 6.1 because typescript-eslint does not
# support newer majors yet. ESLint and @eslint/js are pinned together.
# ---------------------------------------------------------------
step "Installing TypeScript toolchain"
npm install --save-dev "typescript@~5.9" tsx pkgroll rimraf @types/node

step "Installing ESLint"
npm install --save-dev eslint@9 @eslint/js@9 typescript-eslint globals eslint-config-prettier

step "Installing Prettier, lint-staged and Husky"
npm install --save-dev prettier lint-staged husky

step "Installing runtime dependencies"
npm install dotenv express cors
npm install --save-dev @types/express @types/cors

# ---------------------------------------------------------------
# Config files
# ---------------------------------------------------------------
step "Creating tsconfig.json"
cat > tsconfig.json << 'EOF'
{
  "$schema": "https://json.schemastore.org/tsconfig",
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "strict": true,
    "esModuleInterop": true,
    "forceConsistentCasingInFileNames": true,
    "skipLibCheck": true,
    "isolatedModules": true,
    "resolveJsonModule": true,
    "noEmit": true,
    "types": ["node"]
  },
  "include": ["src/**/*.ts"],
  "exclude": ["node_modules", "dist"]
}
EOF

step "Creating eslint.config.js"
cat > eslint.config.js << 'EOF'
import globals from "globals";
import pluginJs from "@eslint/js";
import tseslint from "typescript-eslint";
import prettier from "eslint-config-prettier";

export default [
  { ignores: ["dist/", "node_modules/"] },
  pluginJs.configs.recommended,
  ...tseslint.configs.recommended,
  { languageOptions: { globals: globals.node } },
  prettier,
];
EOF

step "Creating Prettier config"
cat > .prettierrc << 'EOF'
{
  "semi": true,
  "trailingComma": "all",
  "singleQuote": false,
  "printWidth": 100,
  "tabWidth": 2,
  "endOfLine": "auto"
}
EOF

cat > .prettierignore << 'EOF'
dist/
node_modules/
package-lock.json
EOF

step "Creating lint-staged config"
cat > .lintstagedrc.json << 'EOF'
{
  "*.ts": ["prettier --write", "eslint --fix"],
  "*.{md,json}": "prettier --write"
}
EOF

# ---------------------------------------------------------------
# Source + environment
# ---------------------------------------------------------------
step "Creating project structure"
mkdir -p src
cat > src/index.ts << 'EOF'
import "dotenv/config";

console.log("Hello Node");
console.log("Environment:", process.env.NODE_ENV);
EOF

step "Setting up environment variables"
echo "NODE_ENV=development" > .env
echo "NODE_ENV=development" > .env.example

# ---------------------------------------------------------------
# npm scripts
# ---------------------------------------------------------------
step "Configuring npm scripts"
npm pkg set scripts.dev="tsx watch src/index.ts"
npm pkg set scripts.start="node dist/index.js"
npm pkg set scripts.build="rimraf dist && pkgroll --minify"
npm pkg set scripts.typecheck="tsc --noEmit"
npm pkg set scripts.lint="eslint src"
npm pkg set scripts.format="prettier --write ."
npm pkg set scripts.test="echo \"No tests yet\" && exit 0"

# ---------------------------------------------------------------
# Husky v9 (needs the git repo to exist; sets scripts.prepare itself)
# ---------------------------------------------------------------
step "Setting up Husky"
npx husky init
echo "npx lint-staged" > .husky/pre-commit
echo "npm run typecheck && npm run test" > .husky/pre-push

# ---------------------------------------------------------------
# Verify
# ---------------------------------------------------------------
echo -e "${BLUE}🔍 Verifying setup...${NC}"
echo "TypeScript: $(npx tsc -v)"
npm run typecheck
npm run lint

echo -e "${BLUE}🎉 Project setup completed successfully!${NC}"
echo -e "${BLUE}📝 You can start developing with:${NC}"
echo -e "${GREEN}   npm run dev${NC}"