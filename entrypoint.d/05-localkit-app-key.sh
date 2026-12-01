#!/bin/sh
# Give every install its own APP_KEY.
#
# The image used to ship .env.example as .env, APP_KEY included, so every
# Localkit install shared one public encryption key. Anyone who has it can
# forge Laravel's encrypted cookies and Livewire's signed component state.
#
# Order of precedence:
#   1. APP_KEY in the container environment - Laravel never lets .env override
#      a real environment variable, so it already wins and nothing is done here.
#   2. An APP_KEY already in .env that is not the old shared key - e.g. a
#      bind-mounted development checkout with its own .env.
#   3. storage/database/app.key, generated on first boot. storage/database is
#      a volume in the documented compose file, so the key survives image
#      updates and container re-creation.
set -eu

ENV_FILE="$APP_BASE_DIR/.env"
KEY_DIR="$APP_BASE_DIR/storage/database"
KEY_FILE="$KEY_DIR/app.key"

# The key .env.example shipped with up to and including 1.2.0.
SHARED_KEY='base64:YBs//V2+W7/XqB9HBQk0C5Km9miE+UV65dxVxlORTHc='

if [ -n "${APP_KEY:-}" ]; then
    [ "$APP_KEY" = "$SHARED_KEY" ] \
        && echo "⚠️  APP_KEY is set to the key Localkit used to ship publicly - replace it with your own (php artisan key:generate --show)"
    exit 0
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "⚠️  $ENV_FILE not found - skipping APP_KEY setup"
    exit 0
fi

CURRENT=$(sed -n 's/^APP_KEY=//p' "$ENV_FILE" | tail -n 1)
if [ -n "$CURRENT" ] && [ "$CURRENT" != "$SHARED_KEY" ]; then
    exit 0
fi

if [ ! -s "$KEY_FILE" ]; then
    mkdir -p "$KEY_DIR"
    # Same format as `php artisan key:generate --show` for AES-256-CBC, but
    # without booting the app, which needs a key to boot cleanly.
    (umask 077 && php -r 'echo "base64:", base64_encode(random_bytes(32)), PHP_EOL;' > "$KEY_FILE.tmp")
    mv "$KEY_FILE.tmp" "$KEY_FILE"
    echo "🔑 Generated a new APP_KEY in $KEY_FILE"
fi

KEY=$(head -n 1 "$KEY_FILE")
if grep -q '^APP_KEY=' "$ENV_FILE"; then
    # base64 never contains '|' or '&', so the key is safe in this replacement.
    sed -i "s|^APP_KEY=.*|APP_KEY=$KEY|" "$ENV_FILE"
else
    printf '\nAPP_KEY=%s\n' "$KEY" >> "$ENV_FILE"
fi

exit 0
