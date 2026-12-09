#!/usr/bin/env python3
"""Convert the LinCity 1.12.0 map artwork into a LinCity Rebuilt tile archive."""

import argparse
from contextlib import ExitStack
from functools import partial
import io
import math
from pathlib import Path
import re
import struct
import tarfile
import tempfile
import zlib


SOURCE_ROOT = "lincity-1.12.0"
SOURCE_DIRECTORY = f"source/{SOURCE_ROOT}"
ARCHIVE_ROOT = "Classic"
DEFAULT_OUTPUT = Path(__file__).with_name(f"{ARCHIVE_ROOT}.tar")
MAP_TILE = re.compile(rb'^\s*#define\s+CST_\w+_G\s+"([A-Za-z0-9_-]+)\.csi"', re.MULTILINE)
# These sprites live outside the original map type table but were included in OriginalTiles.
EXTRA_TILES = {"commune", "firestation", "im_port", "market", "organic-farm"}


def source_file(source: Path | tarfile.TarFile, path: str) -> bytes:
    if isinstance(source, Path):
        return (source / path).read_bytes()
    member = source.getmember(f"{SOURCE_ROOT}/{path}")
    if not member.isfile():
        raise ValueError(f"{member.name} must be a regular file")
    with source.extractfile(member) as data:
        return data.read()


def read_palette(data: bytes) -> dict[int, bytes]:
    palette = {}
    for line in data.splitlines():
        fields = line.split()[:4]
        if len(fields) != 4 or not all(field.isdigit() for field in fields):
            continue
        index, red, green, blue = map(int, fields)
        if index in palette or not 0 <= index < 256 or max(red, green, blue) > 63:
            raise ValueError(f"Invalid palette entry {index}")
        # Match the existing OriginalTiles conversion from six-bit colors.
        palette[index] = bytes((red << 2, green << 2, blue << 2))
    if len(palette) != 256:
        raise ValueError("Expected 256 colors in colour.pal")
    return palette


def png_chunk(kind: bytes, payload: bytes) -> bytes:
    return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload))


def tile_png(name: str, pixels: bytes, palette: dict[int, bytes]) -> bytes:
    side = math.isqrt(len(pixels))
    if side not in (16, 32, 48, 64) or side * side != len(pixels):
        raise ValueError(f"{name}.csi has an invalid pixel count of {len(pixels)}")
    # CSI stores one palette index per pixel in top-to-bottom row order.
    # Each PNG row starts with filter type zero (unfiltered).
    rows = b"".join(
        b"\x00" + b"".join(palette[pixel] for pixel in pixels[start : start + side])
        for start in range(0, len(pixels), side)
    )
    return b"".join(
        (
            b"\x89PNG\r\n\x1a\n",
            png_chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)),
            png_chunk(b"sRGB", b"\x00"),
            png_chunk(b"IDAT", zlib.compress(rows, level=9)),
            png_chunk(b"IEND", b""),
        )
    )


def add_file(archive: tarfile.TarFile, name: str, data: bytes) -> None:
    member = tarfile.TarInfo(f"{ARCHIVE_ROOT}/{name}")
    member.size = len(data)
    archive.addfile(member, io.BytesIO(data))


def build_archive(source_path: Path, output_path: Path) -> int:
    if source_path.resolve() == output_path.resolve():
        raise ValueError("Choose an output path different from the source archive")

    with ExitStack() as stack:
        source = source_path if source_path.is_dir() else stack.enter_context(tarfile.open(source_path, "r:gz"))
        read_source = partial(source_file, source)

        palette_data = read_source("colour.pal")
        type_header = read_source("lctypes.h")
        palette = read_palette(palette_data)
        map_tiles = {name.decode("ascii") for name in MAP_TILE.findall(type_header)}
        if len(map_tiles) != 269:
            raise ValueError(f"Expected 269 map type sprites, found {len(map_tiles)}")
        names = sorted(map_tiles | EXTRA_TILES)
        with tempfile.TemporaryDirectory(dir=output_path.parent) as temp:
            pending = Path(temp) / output_path.name
            with tarfile.open(pending, "w", format=tarfile.USTAR_FORMAT) as archive:
                directory = tarfile.TarInfo(ARCHIVE_ROOT)
                directory.type = tarfile.DIRTYPE
                directory.mode = 0o755
                archive.addfile(directory)
                add_file(archive, f"{SOURCE_DIRECTORY}/colour.pal", palette_data)
                add_file(archive, f"{SOURCE_DIRECTORY}/lctypes.h", type_header)
                for name in names:
                    path = f"icons/{name}.csi"
                    pixels = read_source(path)
                    add_file(archive, f"{name}.png", tile_png(name, pixels, palette))
                    add_file(archive, f"{SOURCE_DIRECTORY}/{path}", pixels)
                for notice in ("COPYRIGHT", "COPYING"):
                    data = read_source(notice)
                    add_file(archive, notice, data)
                    add_file(archive, f"{SOURCE_DIRECTORY}/{notice}", data)
                script = Path(__file__)
                add_file(archive, script.name, script.read_bytes())
            pending.replace(output_path)
    return len(names)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Original lincity-1.12.0.tar.gz or the bundled source directory")
    parser.add_argument("-o", "--output", type=Path, default=DEFAULT_OUTPUT, help="Output TAR (default: Classic.tar next to the script)")
    args = parser.parse_args()
    try:
        count = build_archive(args.source, args.output)
    except (OSError, tarfile.TarError, KeyError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")
    print(f"Wrote {count} tile PNGs to {args.output}")


if __name__ == "__main__":
    main()
