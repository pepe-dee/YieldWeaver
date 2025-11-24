# YieldWeaver

A composable, multi-strategy yield router for Stacks that aggregates returns across whitelisted DeFi strategies with dynamic weighting and secure share-based accounting.

## Features

- **Multi-Strategy Aggregation** — Route capital across multiple yield strategies via pluggable trait interface
- **Dynamic Weighting** — Admin-controlled strategy weights for flexible capital allocation
- **Share-Based Accounting** — LP shares with pro-rata redemption and transparent share pricing
- **Secure Design** — Admin-only controls, input validation, and reentrancy-safe withdrawal logic
- **Modular Architecture** — Strategy trait standardizes `deposit`, `withdraw`, and `balance-reporting` interfaces

## Quick Start

### Deploy
```bash
clarinet contract deploy
