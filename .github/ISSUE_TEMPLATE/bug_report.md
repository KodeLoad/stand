---
name: Bug report
about: Report a problem with stand
title: ''
labels: bug
assignees: ''

---

**Describe the bug**
A clear and concise description of what the bug is.

**To Reproduce**
Steps to reproduce the behavior:
1. XXX
2. YYY
3. ZZZ
4. See error

**Screenshots**
If applicable, add screenshots to help explain your problem.

**Environment details**
```
Press Ctrl+Shift+F6 (cmd+option+comma on macOS) in stand to copy debug output
about stand and its configuration to the clipboard, and paste it here.

Also say how you installed stand (install.sh, manual build, macOS app or
Linux package) and whether kitty is installed too.
```

**Additional context**
Try to reproduce the problem with `stand --config NONE`. If you cannot, post a
minimal `kitty.conf` that reproduces it. Use the file listed under "Loaded
config files" in the debug output above: it is usually in `~/.config/stand`,
but `KITTY_CONFIG_DIRECTORY` or `XDG_CONFIG_HOME` can move it. If the problem
involves another terminal program, post a minimal config for that program too.

If the problem also happens in [kitty](https://github.com/kovidgoyal/kitty)
itself, please report it to kitty instead.
