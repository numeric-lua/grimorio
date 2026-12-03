--
-- Pure geometry helpers for the molecule extension.
--
-- Kept free of LÖVR so the headless test suite can exercise the maths:
-- centring, camera distance, atom radii and the bond lists per
-- representation.
--
local Geometry = {}

function Geometry.validate(scene)
  if type(scene) ~= "table" then
    return false, "scene must be a table"
  end
  if scene.type ~= "molecule" then
    return false, "scene.type must be 'molecule'"
  end
  if type(scene.atoms) ~= "table" or #scene.atoms == 0 then
    return false, "scene.atoms is empty"
  end
  return true
end

-- Returns centred atoms keyed by atom index plus the drawable bond list.
function Geometry.prepare(scene)
  local ok, err = Geometry.validate(scene)
  if not ok then
    error("molecule_geometry: " .. err, 3)
  end
  local center = scene.center or { 0, 0, 0 }
  local atoms, order = {}, {}
  for _, atom in ipairs(scene.atoms) do
    atoms[atom.index] = {
      index = atom.index,
      x = atom.x - center[1],
      y = atom.y - center[2],
      z = atom.z - center[3],
      radius = atom.radius or 1.8,
      color = atom.color or { 0.6, 0.6, 0.6 },
      element = atom.element,
      name = atom.name,
    }
    order[#order + 1] = atom.index
  end

  local bonds = {}
  for _, bond in ipairs(scene.bonds or {}) do
    if atoms[bond.i] and atoms[bond.j] then
      bonds[#bonds + 1] = {
        i = bond.i, j = bond.j, order = bond.order or 1,
      }
    end
  end

  return {
    atoms = atoms,
    order = order,
    bonds = bonds,
    radius = math.max(scene.radius or 1, 1),
  }
end

function Geometry.camera_distance(scene)
  return math.max((scene.radius or 1) * 2.6, 3)
end

-- World radius of an atom inside a representation (fraction of vdW radius).
function Geometry.atom_radius(atom, representation)
  return (atom.radius or 1.8) * (representation.radius or 0.28)
end

function Geometry.representation_set(representation)
  local set = {}
  for _, index in ipairs(representation.atoms or {}) do
    set[index] = true
  end
  return set
end

-- Bonds whose two atoms are both part of the representation.
function Geometry.bond_segments(prepared, representation)
  local set = Geometry.representation_set(representation)
  local segments = {}
  for _, bond in ipairs(prepared.bonds) do
    if set[bond.i] and set[bond.j] then
      segments[#segments + 1] = bond
    end
  end
  return segments
end

function Geometry.bond_color(first, second)
  local function mix(a, b)
    return ((a or 0.6) + (b or 0.6)) / 2
  end
  return {
    mix(first.color[1], second.color[1]),
    mix(first.color[2], second.color[2]),
    mix(first.color[3], second.color[3]),
  }
end

-- Unit direction and a perpendicular offset used to draw double bonds.
function Geometry.bond_frame(first, second)
  local dx = second.x - first.x
  local dy = second.y - first.y
  local dz = second.z - first.z
  local length = math.sqrt(dx * dx + dy * dy + dz * dz)
  if length == 0 then
    return { 1, 0, 0 }, { 0, 0, 0 }, 0
  end
  local direction = { dx / length, dy / length, dz / length }
  -- Pick the world axis least aligned with the bond, then orthogonalise.
  local axis = { 0, 1, 0 }
  if math.abs(direction[2]) > 0.9 then axis = { 1, 0, 0 } end
  local cx = axis[2] * direction[3] - axis[3] * direction[2]
  local cy = axis[3] * direction[1] - axis[1] * direction[3]
  local cz = axis[1] * direction[2] - axis[2] * direction[1]
  local normal_length = math.sqrt(cx * cx + cy * cy + cz * cz)
  if normal_length == 0 then
    return direction, { 0, 0, 0 }, 0
  end
  return direction, { cx / normal_length, cy / normal_length,
    cz / normal_length }, length
end

return Geometry
