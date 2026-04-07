# CLAUDE.md

## Project

Salesforce DX project — Account Level Manager for the NesponChallenge package. Allows bulk viewing and updating of Account levels (Level 1 / Level 2) with business rule validation.

## Structure

- `NesponChallenge/` — Main Salesforce package
  - `force-app/main/default/classes/` — Apex controllers
  - `force-app/main/default/lwc/` — Lightning Web Components
  - `force-app/main/default/objects/` — Custom objects/fields
- `config/` — Scratch org definitions
- `scripts/` — Apex and SOQL script templates

## Commands

```bash
# Lint
npm run lint

# Tests
npm run test:unit           # Jest LWC unit tests
npm run test:unit:watch     # Watch mode
npm run test:unit:coverage  # With coverage

# Format
npm run prettier            # Check formatting
npm run prettier:fix        # Auto-fix formatting
```

## Conventions

- **API Version**: 66.0 (project), 60.0 (components)
- **Security**: Always use `WITH SECURITY_ENFORCED` in SOQL queries
- **Apex methods**: Use `@AuraEnabled(cacheable=true)` for read operations, `@AuraEnabled` for DML
- **LWC**: SLDS-based UI, toast notifications for user feedback
- **Pre-commit**: Husky runs prettier + eslint + jest on staged files
- **Language**: Code in English, user communication in Spanish when appropriate
