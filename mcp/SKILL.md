---
name: doppio-agent
description: Operate a computer, console or machine through Doppio, a physical USB keyboard, mouse and gamepad controlled over MCP. Use when the user wants an agent to type, click or press buttons on another device through their Doppio dongle, or asks how to connect one.
---

# Doppio

Doppio is a USB dongle plugged into a host. Your tool calls become real key presses and pointer
movement on that host. It needs no software there, so it also works in firmware menus, on
consoles and on embedded devices.

Status: no board has been tested yet. Until then, only the simulated dongle is known to work.

## Connect

1. The user opens the Doppio app (https://doppio.vezz.io), connects to a dongle or picks
   "Try without hardware", opens **Agent**, and taps **Start MCP server**.
2. They give you the address and access key it shows. For Claude Code:
   `claude mcp add --transport http doppio ADDRESS --header "Authorization: Bearer KEY"`
3. Your machine must be on the same network, and the app must stay open.

Treat the access key as a password. Never write it to a file or repeat it in output.

## Work

1. Call `get_status`. Continue only when `usb` is `configured`.
2. You cannot see the host's screen. Ask the user what it shows, or use another tool that can
   see it. Never assume an action worked.
3. Take small steps and check after each one.
4. `type_text` assumes a US keyboard layout on the host. If symbols come out wrong, say so and
   ask about the layout.
5. Pointer movement is relative and the host may accelerate it. Prefer keyboard shortcuts.
6. Tools switch profile by themselves. Each switch looks like an unplug and replug.
7. If anything looks wrong, call `release_all` first.

## Limits

- Only act on devices the user owns or is allowed to test.
- Ask before anything destructive: deleting, formatting, flashing, buying, sending.
- Do not type passwords unless the user gives one for that exact purpose.
