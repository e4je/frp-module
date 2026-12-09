import sys
from zipfile import ZipFile

required = {
    "module.prop", "customize.sh", "config.sh", "service.sh", "update.sh",
    "release.sh", "webui.sh", "frpc.toml.example", "README.md",
    "webroot/index.html", "webroot/app.js", "webroot/editor.js",
}
with ZipFile(sys.argv[1]) as archive:
    files = [item for item in archive.infolist() if not item.is_dir()]
    assert sorted(item.filename for item in files) == sorted(required)
    for item in files:
        data = archive.read(item)
        assert data and "\r" not in data.decode("utf-8"), item.filename
    print(f"Verified all {len(files)} files and LF line endings")
