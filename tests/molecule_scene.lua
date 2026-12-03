local root = (arg and arg[0] or "tests/molecule_scene.lua"):match("^(.*)/tests/") or "."
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

local Geometry = require("extensions.support.molecule_geometry")
local Molecule = require("extensions.molecule")

local function eq(actual, expected, label)
  if actual ~= expected then
    error((label or "value") .. ": expected " .. tostring(expected) ..
      ", got " .. tostring(actual), 2)
  end
end

local function near(actual, expected, tolerance, label)
  if math.abs(actual - expected) > tolerance then
    error((label or "value") .. ": expected " .. tostring(expected) ..
      ", got " .. tostring(actual), 2)
  end
end

local function scene()
  return {
    type = "molecule",
    version = 1,
    frame = 1,
    n_frames = 2,
    atoms = {
      { index = 1, x = 0, y = 0, z = 0, element = "C",
        radius = 1.7, color = { 0.5, 0.5, 0.5 } },
      { index = 2, x = 1.5, y = 0, z = 0, element = "O",
        radius = 1.52, color = { 1, 0, 0 } },
    },
    bonds = { { i = 1, j = 2, order = 1 } },
    representations = {
      { kind = "ball-and-stick", radius = 0.28, bond_radius = 0.1,
        atoms = { 1, 2 } },
    },
    center = { 0.75, 0, 0 },
    radius = 1.5,
  }
end

-- Geometry ------------------------------------------------------------------

local prepared = Geometry.prepare(scene())
eq(prepared.atoms[1].x, -0.75, "atom 1 centred")
eq(prepared.atoms[2].x, 0.75, "atom 2 centred")
eq(#prepared.bonds, 1, "bond count")
near(prepared.radius, 1.5, 1e-12, "radius")
near(Geometry.camera_distance(scene()), 3.9, 1e-12, "camera distance")
near(Geometry.atom_radius(prepared.atoms[1], scene().representations[1]),
  0.476, 1e-12, "atom radius")

local only_oxygen = Geometry.bond_segments(prepared,
  { atoms = { 2 }, radius = 0.28, bond_radius = 0.1 })
eq(#only_oxygen, 0, "bonds need both atoms in the representation")

local color = Geometry.bond_color(prepared.atoms[1], prepared.atoms[2])
near(color[1], 0.75, 1e-12, "bond colour red")
near(color[3], 0.25, 1e-12, "bond colour blue")

local direction, normal, length = Geometry.bond_frame(prepared.atoms[1],
  prepared.atoms[2])
eq(direction[1], 1, "bond direction x")
near(normal[1] * direction[1] + normal[2] * direction[2] +
  normal[3] * direction[3], 0, 1e-12, "normal is perpendicular")
near(length, 1.5, 1e-12, "bond length")

local fine, message = Geometry.validate({ type = "plot" })
eq(fine, false, "invalid scene rejected")
assert(message:find("molecule", 1, true))

-- Renderer (headless LÖVR stubs) --------------------------------------------

vec3 = function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
local matrix = setmetatable({}, { __index = function(self)
  return function() return self end
end })
mat4 = function() return matrix end
lovr = {
  graphics = {
    newShader = function() return { kind = "shader" } end,
  },
}

local function recorder()
  local calls = {}
  local pass = setmetatable({}, {
    __index = function(_, name)
      return function(_, ...) calls[#calls + 1] = { name = name, ... } end
    end,
  })
  return pass, calls
end

local function count(calls, name)
  local total = 0
  for _, call in ipairs(calls) do
    if call.name == name then total = total + 1 end
  end
  return total
end

local pass, calls = recorder()
Molecule.render(pass, 0, 800, 600, { scene = scene() })
eq(count(calls, "setProjection"), 1, "projection")
eq(count(calls, "setViewPose"), 1, "view pose")
eq(count(calls, "setDepthTest"), 2, "depth test on and off")
eq(count(calls, "setShader"), 2, "shader on and off")
eq(count(calls, "sphere"), 2, "two atoms")
eq(count(calls, "cylinder"), 1, "one bond")

local double = scene()
double.bonds[1].order = 2
local double_pass, double_calls = recorder()
Molecule.render(double_pass, 0, 800, 600, { scene = double })
eq(count(double_calls, "cylinder"), 2, "double bond draws two lines")

local empty_pass, empty_calls = recorder()
Molecule.render(empty_pass, 0, 800, 600, {})
eq(#empty_calls, 0, "no scene draws nothing")

-- Interaction ---------------------------------------------------------------

local state = { scene = scene(), distance = Geometry.camera_distance(scene()) }
Molecule.pointer(state, { type = "down" })
Molecule.pointer(state, { type = "move", dx = 30, dy = 10 })
assert(state.yaw > 0.6 and state.pitch > 0.25)
Molecule.pointer(state, { type = "up" })
local before = state.distance
Molecule.pointer(state, { type = "wheel", dy = 1 })
assert(state.distance > before, "wheel zooms out")
Molecule.key(state, { key = "r", pressed = true })
eq(state.distance, nil, "r resets distance")

-- Cartoon -----------------------------------------------------------------

local cartoon_scene = {
  type = "molecule", version = 1, frame = 1, n_frames = 1,
  atoms = {
    { index = 1, x = 0, y = 0, z = 0, element = "C",
      radius = 1.7, color = { 0.5, 0.5, 0.5 } },
    { index = 2, x = 3, y = 0, z = 0, element = "C",
      radius = 1.7, color = { 0.5, 0.5, 0.5 } },
  },
  bonds = {},
  representations = {
    { kind = "cartoon", radius = 0, bond_radius = 0, atoms = {},
      segments = {
        { structure = "H", color = { 0.9, 0.3, 0.3 }, quads = 2,
          points = {
            { 0, 0, 0 }, { 1, 0, 0 },
            { 0, 0, 1 }, { 1, 0, 1 },
            { 0, 0, 2 }, { 1, 0, 2 },
          } },
      } },
  },
  center = { 0, 0, 0 }, radius = 3,
}

local cartoon_pass, cartoon_calls = recorder()
Molecule.render(cartoon_pass, 0, 800, 600, { scene = cartoon_scene })
eq(count(cartoon_calls, "cylinder"), 6, "two quads with three rails each")
eq(count(cartoon_calls, "sphere"), 0, "cartoon draws no spheres")

-- Mesh path ---------------------------------------------------------------
lovr.graphics.newMesh = function(vertices, options)
  return { vertices = vertices, options = options }
end
local mesh_pass, mesh_calls = recorder()
Molecule.render(mesh_pass, 0, 800, 600, { scene = cartoon_scene })
eq(count(mesh_calls, "draw"), 1, "one ribbon mesh draw")
eq(count(mesh_calls, "cylinder"), 0, "mesh path replaces cylinders")
local mesh
for _, call in ipairs(mesh_calls) do
  if call.name == "draw" then mesh = call[1] end
end
assert(mesh ~= nil, "mesh was passed to draw")
eq(#mesh.vertices, 24, "two quads, front and back triangles")
eq(#mesh.vertices[1], 8, "position, normal and uv per vertex")
lovr.graphics.newMesh = nil

-- Surface path ------------------------------------------------------------
local surface_scene = {
  type = "molecule", version = 1, frame = 1, n_frames = 1,
  atoms = {
    { index = 1, x = 0, y = 0, z = 0, element = "C",
      radius = 1.7, color = { 0.5, 0.5, 0.5 } },
  },
  bonds = {},
  representations = {
    { kind = "surface", radius = 0, bond_radius = 0, atoms = {},
      color = { 0.72, 0.75, 0.80 },
      triangles = {
        { 0, 0, 0, 1, 0, 0, 0, 1, 0 },
        { 0, 0, 0, 0, 1, 0, 0, 0, 1 },
      } },
  },
  center = { 0, 0, 0 }, radius = 2,
}
lovr.graphics.newMesh = function(vertices, options)
  return { vertices = vertices, options = options }
end
local surface_pass, surface_calls = recorder()
Molecule.render(surface_pass, 0, 800, 600, { scene = surface_scene })
eq(count(surface_calls, "draw"), 1, "one surface mesh draw")
local surface_mesh
for _, call in ipairs(surface_calls) do
  if call.name == "draw" then surface_mesh = call[1] end
end
eq(#surface_mesh.vertices, 12, "two triangles, both faces")
lovr.graphics.newMesh = nil

print("molecule scene tests ok")
