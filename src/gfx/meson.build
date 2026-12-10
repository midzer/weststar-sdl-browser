# gfx: the in-tree 2D rasterizer replacing Cairo (see docs/porting-to-sdl.md).
weststar_gfx_sources = files(
  'gfx-composite.c',
  'gfx-context.c',
  'gfx-matrix.c',
  'gfx-path.c',
  'gfx-pattern.c',
  'gfx-raster.c',
  'gfx-region.c',
  'gfx-stroke.c',
  'gfx-surface.c',
)

weststar_gfx_lib = static_library(
  'weststar-gfx',
  weststar_gfx_sources,
  dependencies: [libm, zlib],
)

weststar_gfx_dep = declare_dependency(
  link_with: weststar_gfx_lib,
  include_directories: include_directories('.'),
  dependencies: [libm, zlib],
)
