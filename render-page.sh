#!/bin/sh
# Fills in index.html from environment variables, then starts nginx as normal.
#
#   RETURN_DATE    Date the service is back, as YYYY-MM-DD (optional)
#   RETURN_TIME    Time the service is back, e.g. 9am (optional, needs RETURN_DATE)
#   SUPPORT_EMAIL  Support team email address (optional, from a secret)
set -eu

TEMPLATE=/opt/bitnami/nginx/templates/index.html.template
OUTPUT=/app/index.html

# Escapes text so it is shown as-is in the page, rather than read as HTML.
html_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

RETURN_TIME=$(html_escape "${RETURN_TIME:-}")
SUPPORT_EMAIL=$(html_escape "${SUPPORT_EMAIL:-}")

RETURN_MESSAGE="Try again later."
if [ -n "${RETURN_DATE:-}" ]; then
  # Only accept YYYY-MM-DD, and only real dates: `date -d` also reads formats like
  # 07/12/2026 (as US month/day) or "next monday", and rolls over dates like 2026-02-30.
  if echo "$RETURN_DATE" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' &&
    [ "$(date -d "$RETURN_DATE" '+%Y-%m-%d' 2>/dev/null)" = "$RETURN_DATE" ] &&
    formatted_date=$(date -d "$RETURN_DATE" '+%A %-d %B %Y' 2>/dev/null); then
    if [ -n "${RETURN_TIME:-}" ]; then
      RETURN_MESSAGE="You can use it from ${RETURN_TIME} on ${formatted_date}."
    else
      RETURN_MESSAGE="You can use it from ${formatted_date}."
    fi
  else
    echo "WARNING: RETURN_DATE '$RETURN_DATE' is not a valid date (expected YYYY-MM-DD), showing 'Try again later.'" >&2
  fi
fi

SUPPORT_MESSAGE=""
if [ -n "${SUPPORT_EMAIL:-}" ]; then
  SUPPORT_MESSAGE="<p class=\"govuk-body\">If you need help, contact the support team at <a class=\"govuk-link govuk-!-text-break-word\" href=\"mailto:${SUPPORT_EMAIL}\">${SUPPORT_EMAIL}</a>.</p>"
fi

export RETURN_MESSAGE SUPPORT_MESSAGE
envsubst '${RETURN_MESSAGE} ${SUPPORT_MESSAGE}' < "$TEMPLATE" > "$OUTPUT"
echo "Maintenance page: $RETURN_MESSAGE"

exec /opt/bitnami/scripts/nginx/entrypoint.sh "$@"
