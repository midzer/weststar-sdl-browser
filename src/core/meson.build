# nscore — the in-tree core library that takes GLib's place: containers,
# strings, printf, errors, logging, key files, checksums, URIs and file
# names (ns-*.c), and UTF-8, UTF-16 and Unicode properties (ns-unicode.c;
# tables made by scripts/gen-unicode-tables.py).
# glib.h here gives the engine GLib's names over it, so this directory
# comes first on the include path. Plain C11; no GLib.
# Public surface: `nscore_dep`. See docs/porting-to-sdl.md, stage 6.5.

ns_unicode_sources = files('ns-unicode.c')

nscore_sources = files(
  'ns-array.c',
  'ns-base64.c',
  'ns-checksum.c',
  'ns-error.c',
  'ns-file.c',
  'ns-hash.c',
  'ns-keyfile.c',
  'ns-list.c',
  'ns-log.c',
  'ns-markup.c',
  'ns-mem.c',
  'ns-path.c',
  'ns-strfuncs.c',
  'ns-string.c',
  'ns-uri.c',
) + ns_unicode_sources

# MinGW: its own C99 printf (and strtod) in place of the old C runtime's,
# whose printf knows neither %zu nor %lld on Windows XP.
nscore_c_args = []
if host_machine.system() == 'windows'
  nscore_c_args += ['-D__USE_MINGW_ANSI_STDIO=1']
endif
# nscore is compiled outside link-time optimization, so the engine calls
# it as it called GLib's shared library: through the declared interface.
# Inlined into the engine under LTO, its allocator's zero-size path and
# its string helpers set off gcc's -Wstringop-overflow at link time on
# code that is correct.
if get_option('b_lto')
  nscore_c_args += ['-fno-lto']
endif

nscore_lib = static_library('nscore',
  nscore_sources,
  c_args: nscore_c_args,
)

nscore_dep = declare_dependency(
  link_with: nscore_lib,
  include_directories: include_directories('.'),
)
