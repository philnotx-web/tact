# MediaRemoteAdapter (vendored)

Source: https://github.com/ungive/mediaremote-adapter
Commit: 9e9dcbe4f05e322a35e818c256b3e960c3a74f28 (2026-11-27)
License: BSD 3-Clause (see LICENSE), © 2025 Jonas van den Berg and contributors

Only the files needed to build `MediaRemoteAdapter.framework` and the Perl
entry script are included. `build.sh` compiles the framework with clang
(same source list and flags as the upstream CMakeLists.txt), so CMake is not
required. Tact launches `/usr/bin/perl mediaremote-adapter.pl <framework> stream`
and reads JSON lines from stdout.
