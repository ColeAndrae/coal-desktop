#!/bin/sh
# Fixed fictional dialogue for offline recording. No model or credentials.
printf '\033[?25l\033[2J\033[H'
case "$1" in
Atlas)
    printf '\n  \033[1;36m◆  Atlas\033[0m    \033[90morbit  /  simulation\033[0m\n\n'
    printf '  \033[90m›\033[0m  What happens if I change launch speed?\n\n'
    printf '  \033[36m●\033[0m  Hold the starting radius at one. Sweep\n     three speeds and compare the farthest\n     point in each orbit.\n\n'
    printf '     \033[90mLaunch speed      Prediction\033[0m\n'
    printf '     \033[33m0.80\033[0m              Falls inward\n'
    printf '     \033[36m1.00\033[0m              Near circle\n'
    printf '     \033[34m1.12\033[0m              Wider ellipse\n\n'
    printf '     Start with \033[36morbit.py\033[0m. The peak radius\n     should climb past \033[1m1.6\033[0m on the last run.\n\n';;
Mentor)
    printf '\n  \033[1;36m◆  Mentor\033[0m    \033[90morbit  /  numerical methods\033[0m\n\n'
    printf '  \033[90m›\033[0m  Why update velocity first?\n\n'
    printf '  \033[36m●\033[0m  The order matters. Look at the update\n     in the integration loop.\n\n'
    printf '     \033[35mvelocity\033[0m  +=  acceleration * dt\n     \033[35mposition\033[0m  +=  velocity * dt\n\n'
    printf '     The second line uses the \033[36mnew velocity\033[0m.\n     This is symplectic Euler.\n\n'
    printf '     Try halving the time step. How much\n     does that change the peak radius?\n\n';;
Forge)
    printf '\n  \033[1;36m◆  Forge\033[0m    \033[90morbit  /  checks\033[0m\n\n'
    printf '  \033[90m›\033[0m  How do I check the simulation?\n\n'
    printf '  \033[36m●\033[0m  At unit speed, check the radius stays\n     within one percent of one.\n\n'
    printf '     \033[35mfrom\033[0m orbit \033[35mimport\033[0m trace\n     \033[35mfrom\033[0m math \033[35mimport\033[0m hypot\n\n'
    printf '     radius = [hypot(*p) \033[35mfor\033[0m p \033[35min\033[0m trace(1)]\n     \033[35massert\033[0m max(radius) < \033[33m1.01\033[0m\n     \033[35massert\033[0m min(radius) > \033[33m0.99\033[0m\n\n';;
esac
printf '  \033[90m─────────────────────────────────────────\033[0m\n  \033[36m›\033[0m  \033[7m \033[0m\n'
while read -r line; do :; done
