#!/bin/bash
#
# Weekly update check (server cron: Mon 08:00 Europe/Vienna → /usr/local/bin/check-updates.sh).
# Appends a dated section to /var/log/update-check.log each run.
#
set -euo pipefail

LOG_FILE="/var/log/update-check.log"
EMAIL_TO="root"

echo "=====================================" >> "$LOG_FILE"
echo "Update-Check: $(date)" >> "$LOG_FILE"
echo "=====================================" >> "$LOG_FILE"

echo "DNF Metadata wird aktualisiert..." >> "$LOG_FILE"
dnf makecache --refresh >> "$LOG_FILE" 2>&1

echo "" >> "$LOG_FILE"
echo "--- Verfügbare Updates (nicht alles davon ist Pflicht) ---" >> "$LOG_FILE"
echo "Pflicht: nur Security Critical und Important. Feature-Patches und Bugfixes sind kein wöchentliches Muss." >> "$LOG_FILE"
UPDATES=$(dnf check-update 2>&1)
UPDATE_COUNT=$(echo "$UPDATES" | grep -E "^[a-zA-Z0-9]" | wc -l)

if [ "$UPDATE_COUNT" -gt 0 ]; then
    echo "Es sind $UPDATE_COUNT Paketzeilen verfügbar (Summe, nicht die Pflicht-Liste):" >> "$LOG_FILE"
    echo "$UPDATES" >> "$LOG_FILE"
else
    echo "Keine Updates verfügbar. System ist aktuell." >> "$LOG_FILE"
fi

echo "" >> "$LOG_FILE"
echo "--- Sicherheitsupdates (nur Critical/Important sind Pflicht) ---" >> "$LOG_FILE"
SECURITY_UPDATES=$(dnf updateinfo list --security 2>&1 || true)
SECURITY_COUNT=$( { printf '%s\n' "$SECURITY_UPDATES" | grep -E "^(ALSA|RHSA|RHBA|RHEA|FEDORA)-" || true; } | wc -l | tr -d '[:space:]')
CRITICAL_COUNT=0
IMPORTANT_COUNT=0
FEATURE_COUNT=0
FEATURE_LIST=$(dnf updateinfo list --enhancement 2>&1 || true)
FEATURE_COUNT=$( { printf '%s\n' "$FEATURE_LIST" | grep -E "^(ALSA|RHSA|RHBA|RHEA|FEDORA)-" || true; } | awk '{print $1}' | sort -u | grep -c . || true)

if [ "$SECURITY_COUNT" -gt 0 ]; then
    echo "Sicherheits-Paketzeilen gesamt: $SECURITY_COUNT (inkl. Moderate/Low — nicht alles davon ist Pflicht)." >> "$LOG_FILE"
    echo "$SECURITY_UPDATES" >> "$LOG_FILE"

    echo "" >> "$LOG_FILE"
    echo "--- Kritische/Wichtige Sicherheitsupdates ---" >> "$LOG_FILE"
    IMPORTANT=$(dnf updateinfo list --sec-severity=Important 2>&1 || true)
    CRITICAL=$(dnf updateinfo list --sec-severity=Critical 2>&1 || true)

    IMPORTANT_COUNT=$( { printf '%s\n' "$IMPORTANT" | grep -E "^(ALSA|RHSA|RHBA|RHEA|FEDORA)-" || true; } | wc -l | tr -d '[:space:]')
    CRITICAL_COUNT=$( { printf '%s\n' "$CRITICAL" | grep -E "^(ALSA|RHSA|RHBA|RHEA|FEDORA)-" || true; } | wc -l | tr -d '[:space:]')

    if [ "$CRITICAL_COUNT" -gt 0 ]; then
        echo "🔴 CRITICAL: $CRITICAL_COUNT — Pflicht im nächsten Fenster" >> "$LOG_FILE"
        echo "$CRITICAL" >> "$LOG_FILE"
    fi

    if [ "$IMPORTANT_COUNT" -gt 0 ]; then
        echo "🟠 IMPORTANT: $IMPORTANT_COUNT — Pflicht im nächsten Fenster" >> "$LOG_FILE"
        echo "$IMPORTANT" >> "$LOG_FILE"
    fi

    if [ "$CRITICAL_COUNT" -gt 0 ] || [ "$IMPORTANT_COUNT" -gt 0 ]; then
        if command -v mail &> /dev/null; then
            mail -s "⚠️  Server: ${CRITICAL_COUNT} Critical, ${IMPORTANT_COUNT} Important Security" "$EMAIL_TO" <<EOF
Security Critical: ${CRITICAL_COUNT} — im nächsten Wartungsfenster einspielen.
Security Important: ${IMPORTANT_COUNT} — im nächsten Wartungsfenster einspielen.
Feature-Patches: ${FEATURE_COUNT} — kein wöchentliches Muss.
Weitere Paketzeilen in check-update: ${UPDATE_COUNT} — das ist die Gesamtliste, nicht die Pflicht.

Nur Critical und Important sind der Anlass dieser Mail.
Details: /var/log/update-check.log
EOF
        fi
    else
        echo "Keine Critical/Important-Security. Keine Pflicht-Mail." >> "$LOG_FILE"
    fi
else
    echo "Keine Sicherheitsupdates verfügbar." >> "$LOG_FILE"
fi

echo "Feature-Patches (Enhancement, kein wöchentliches Muss): $FEATURE_COUNT" >> "$LOG_FILE"

echo "" >> "$LOG_FILE"
echo "--- Kernel-Status (at check time) ---" >> "$LOG_FILE"
CURRENT_KERNEL=$(uname -r)
LATEST_KERNEL=$(rpm -q kernel --last 2>/dev/null | head -1 | sed 's/kernel-//' | awk '{print $1}')
echo "Aktuell laufender Kernel: $CURRENT_KERNEL" >> "$LOG_FILE"
echo "Neuester installierter Kernel: $LATEST_KERNEL" >> "$LOG_FILE"

if [ "$CURRENT_KERNEL" != "$LATEST_KERNEL" ]; then
    echo "⚠️  Ein Neustart ist erforderlich, um den neuen Kernel zu aktivieren!" >> "$LOG_FILE"
else
    echo "OK: Laufender Kernel entspricht dem zuletzt installierten Paket." >> "$LOG_FILE"
fi

echo "" >> "$LOG_FILE"
echo "Update-Check abgeschlossen." >> "$LOG_FILE"
echo "" >> "$LOG_FILE"

logger -t update-check "Updates: $UPDATE_COUNT verfügbar, Sicherheitsupdates: $SECURITY_COUNT (Critical: $CRITICAL_COUNT, Important: $IMPORTANT_COUNT)"

exit 0
