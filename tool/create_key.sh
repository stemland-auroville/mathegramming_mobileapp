#!/bin/bash
# Creates the key that signs release builds. Run it once:  bash tool/create_key.sh
#
# Writes android/app/mathegramming_keystore.jks and android/key.properties. Git ignores
# both. Never share them, and keep a backup outside this project.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077 # only you can read the new files

keystore=android/app/mathegramming_keystore.jks
properties=android/key.properties
for file in "$keystore" "$properties"; do
  if [ -e "$file" ]; then
    echo "$file already exists. Nothing was changed."
    exit 1
  fi
done
for file in "$keystore" "$properties"; do
  if ! git check-ignore -q "$file"; then
    echo "Git does not ignore $file, so it could be shared by accident. Stopped."
    exit 1
  fi
done

keytool="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"
[ -x "$keytool" ] || keytool=$(command -v keytool) || { echo "keytool was not found. Install Android Studio."; exit 1; }

echo "Choose a password for the release key. It stays hidden while you type."
while true; do
  IFS= read -r -s -p "Password (at least 6 characters): " password; echo
  if [ "${#password}" -lt 6 ]; then echo "That is too short."; continue; fi
  if LC_ALL=C grep -q '[^!-~]' <<< "$password"; then
    echo "Use only English letters, digits and symbols, without spaces."; continue
  fi
  IFS= read -r -s -p "The same password again: " again; echo
  [ "$password" = "$again" ] && break
  echo "The passwords are different. Try again."
done

# through the environment, so the password never shows in the list of programs
SNAP_KEY_PASSWORD=$password "$keytool" -genkeypair -keystore "$keystore" -storetype PKCS12 \
  -alias mathegramming -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Mathegramming, O=Stemland, L=Auroville, C=IN" \
  -storepass:env SNAP_KEY_PASSWORD -keypass:env SNAP_KEY_PASSWORD

escaped=${password//\\/\\\\} # a backslash is special in this file
cat > "$properties" <<END
storePassword=$escaped
keyPassword=$escaped
keyAlias=mathegramming
storeFile=mathegramming_keystore.jks
END

echo
echo "Done. Created:"
echo "  $keystore"
echo "  $properties"
echo "Now copy both to a safe place outside this project."
