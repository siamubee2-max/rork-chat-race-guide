#!/usr/bin/env node
/* global __dirname */ // script CommonJS exécuté par node (ESLint voit un contexte navigateur)

const fs = require('fs');
const path = require('path');

const rootDir = path.resolve(__dirname, '..');

const checks = [
  {
    file: 'context/auth.tsx',
    pattern: /EXPO_PUBLIC_DEMO_PASSWORD|Demo1234!/,
    message: 'Public demo credentials must never be referenced from client auth code.',
  },
  {
    file: 'context/auth.tsx',
    pattern: /subscription_(tier|expiry)\s*:/,
    message: 'Client auth code must not write subscription tier/expiry columns (server-owned: RevenueCat webhook).',
  },
  {
    file: 'backend/trpc/routes/ai.ts',
    pattern: /breedIdentify:\s*publicProcedure/,
    message: 'AI image identification must not be exposed as a public procedure.',
  },
  {
    file: 'backend/trpc/routes/profile.ts',
    pattern: /subscription_tier:\s*z/,
    message: 'Profile update schema must not allow direct subscription tier mutation.',
  },
  {
    file: 'backend/trpc/create-context.ts',
    pattern: /SUPABASE_SERVICE_ROLE_KEY/,
    message: 'tRPC context must use the anon key + caller JWT (service-role bypasses RLS for unauthenticated requests).',
  },
  {
    file: 'backend/trpc/routes/subscription.ts',
    pattern: /subscription_(platform|entitlements)\s*[,}]/,
    message: 'subscription_platform/subscription_entitlements columns do not exist in profiles (status route was returning 500).',
  },
  {
    file: 'scripts/setup-demo-account.js',
    pattern: /Password\s*:.*DEMO_PASSWORD/,
    message: 'Demo setup script must not print the configured password to logs.',
  },
  {
    file: '../.mcp.json',
    pattern: /"https:\/\/mcp\.supabase\.com\/(?![^"]*[?&]read_only=true(?:[&"]))[^"]*"/,
    message: 'The committed Supabase MCP server must be read-only (read_only=true in its URL).',
  },
];

const failures = [];

for (const check of checks) {
  const filePath = path.join(rootDir, check.file);
  const content = fs.readFileSync(filePath, 'utf8');

  if (check.pattern.test(content)) {
    failures.push(`${check.file}: ${check.message}`);
  }
}

if (failures.length > 0) {
  console.error('Security checks failed:\n');
  for (const failure of failures) {
    console.error(`- ${failure}`);
  }
  process.exit(1);
}

console.log('Security checks passed.');