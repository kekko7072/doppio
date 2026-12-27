# Contributing

Bug reports, device profiles and pull requests are welcome. Please follow the
[code of conduct](CODE_OF_CONDUCT.md) and the [acceptable use rules](DISCLAIMER.md).

Doppio is also offered under commercial licenses, so contributions need one extra permission.
By opening a pull request you confirm that you wrote the contribution, or have the right to
submit it, and that you grant Francesco Vezzani a perpetual, worldwide, non-exclusive,
royalty-free, irrevocable license to use, change, sublicense and relicense it, including
commercially. You keep your copyright. Say so in the pull request if you cannot agree.

Before you open one:

```bash
(cd app && flutter analyze && flutter test)
(cd mcp && npm ci && npm test)
```

Protocol changes start in `protocol/PROTOCOL.md` and `protocol/vectors.json`.
Profiles must not use a real manufacturer's VID and PID.
