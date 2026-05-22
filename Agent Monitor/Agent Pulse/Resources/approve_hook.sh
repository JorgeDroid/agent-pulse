#!/bin/bash
# Claude Code Hook: Pre-Tool Approval via Agent Monitor
#
# This script is designed to be used with Claude Code's Hooks system.
# When the Agent Monitor app's "Approve" button is clicked, it creates
# a flag file. This hook checks for that flag and approves the tool use.
#
# Setup: Add this to your Claude Code settings (~/.claude/settings.json):
#
# {
#   "hooks": {
#     "preToolUse": [{
#       "matcher": "",
#       "hooks": [{
#         "type": "command",
#         "command": "/path/to/approve_hook.sh"
#       }]
#     }]
#   }
# }

FLAG_DIR="/tmp/claude-agent-monitor"
FLAG_FILE="$FLAG_DIR/approve.flag"

if [ -f "$FLAG_FILE" ]; then
    # Read the flag, approve, and clean up
    rm -f "$FLAG_FILE"
    exit 0  # Exit 0 = approve
fi

# No flag file = do nothing (let Claude Code handle normally)
exit 0
