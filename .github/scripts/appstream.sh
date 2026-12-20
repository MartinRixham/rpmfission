#!/bin/bash
# Add an AppStream catalogue to a dnf repository's metadata, from which GNOME
# Software and KDE Discover list its applications.
#
#   appstream.sh <dir-of-rpms> <repodata-dir> <origin>
#
# The catalogue has the newest build of each package that ships a metainfo
# file. Run it before signing repomd.xml, which it changes.
#
# appstreamcli composes from a directory tree rather than an RPM, so each
# package is unpacked and composed by itself, and its name added to its
# components: software centres need it to install them.
set -euo pipefail

rpms=$(realpath "$1")
repodata=$(realpath "$2")
origin=$3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/icons"

newest=$(dnf repomanage --new --keep 1 "$rpms")
while read -r rpm; do
    files=$(rpm -qpl "$rpm")
    grep -qE '^/usr/share/metainfo/.*\.xml$' <<< "$files" || continue
    name=$(rpm -qp --qf '%{NAME}' "$rpm")
    root=$work/root/$name
    out=$work/out/$name
    mkdir -p "$root" "$out"
    (cd "$root" && rpm2cpio "$rpm" | cpio -idm --quiet \
        './usr/share/metainfo/*' './usr/share/applications/*' \
        './usr/share/icons/*' './usr/share/pixmaps/*')
    # Fails if any component has an error, but still writes the good ones. One
    # package's metainfo must not stop the publish.
    appstreamcli compose --no-net --no-color --print-report=full \
        --origin="$origin" --result-root="$out" --data-dir="$out" \
        --icons-dir="$work/icons" "$root" ||
        echo "::warning::$name has errors in its AppStream metadata"
    xml=$out/$origin.xml.gz
    [ -f "$xml" ] || continue
    # The components, without the XML declaration and root element. Only a
    # component's own id is indented by four spaces.
    zcat "$xml" | sed -n '/^  <component[ >]/,/^  <\/component>/p' |
        sed "s|^    <id>.*</id>\$|&\n    <pkgname>$name</pkgname>|" \
        >> "$work/components"
done <<< "$newest"

if [ ! -s "$work/components" ]; then
    echo "No applications for the AppStream catalogue"
    exit 0
fi

{
    echo '<?xml version="1.0" encoding="utf-8"?>'
    echo "<components version=\"1.0\" origin=\"$origin\">"
    cat "$work/components"
    echo '</components>'
} > "$work/appstream.xml"
ids=$(grep -c '^    <id>' "$work/appstream.xml")
names=$(grep -c '^    <pkgname>' "$work/appstream.xml")
components=$(grep -c '^  <component[ >]' "$work/appstream.xml")
if [ "$ids" -ne "$components" ] || [ "$names" -ne "$components" ]; then
    echo "::error::$components AppStream components, but $ids ids and $names package names"
    exit 1
fi
# Clients tell the files' types by their names, .xml.gz and .tar.gz, which
# modifyrepo_c gives them as it compresses them
modifyrepo_c --compress-type=gz --mdtype=appstream "$work/appstream.xml" "$repodata"

# The tarball holds a directory per size, such as 64x64
tar -C "$work/icons" --sort=name --mtime=@0 --owner=0 --group=0 \
    -cf "$work/appstream-icons.tar" .
modifyrepo_c --compress-type=gz --mdtype=appstream-icons \
    "$work/appstream-icons.tar" "$repodata"
echo "$components applications in the AppStream catalogue"
