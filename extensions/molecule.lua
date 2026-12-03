--
-- Built-in molecular viewer: draws a chem.scene scene (atoms as spheres,
-- bonds as cylinders) into the shared extension Pass.
--
-- The scene arrives through the surface state, put there by the notebook
-- renderer when `cell.scene` is a table with `type = "molecule"`.
--
local Geometry = require("extensions.support.molecule_geometry")
local Shading = require("ui.shading")

local Molecule = {
  id = "molecule",
  version = 1,
  title = "Molecular viewer",
  permissions = { "graphics" },
}

local function set_color(pass, color, alpha)
  pass:setColor(color[1], color[2], color[3], alpha or 1)
end

-- Builds a double-sided triangle strip for one secondary-structure segment.
-- Returns nil when the LÖVR build has no Mesh constructor, so the renderer can
-- fall back to cylinders.
local function ribbon_mesh(segment)
  if not (lovr and lovr.graphics and lovr.graphics.newMesh) then
    return nil
  end
  local points = segment.points
  local vertices = {}
  local function push(point, nx, ny, nz)
    vertices[#vertices + 1] = {
      point[1], point[2], point[3], nx, ny, nz, 0, 0,
    }
  end
  for quad = 1, segment.quads or 0 do
    local left1, right1 = points[2 * quad - 1], points[2 * quad]
    local left2, right2 = points[2 * quad + 1], points[2 * quad + 2]
    if left1 and right1 and left2 and right2 then
      local ax, ay, az = right1[1] - left1[1], right1[2] - left1[2],
        right1[3] - left1[3]
      local bx, by, bz = left2[1] - left1[1], left2[2] - left1[2],
        left2[3] - left1[3]
      local nx = ay * bz - az * by
      local ny = az * bx - ax * bz
      local nz = ax * by - ay * bx
      local length = math.sqrt(nx * nx + ny * ny + nz * nz)
      if length == 0 then nx, ny, nz, length = 0, 1, 0, 1 end
      nx, ny, nz = nx / length, ny / length, nz / length
      push(left1, nx, ny, nz); push(right1, nx, ny, nz)
      push(left2, nx, ny, nz)
      push(right1, nx, ny, nz); push(right2, nx, ny, nz)
      push(left2, nx, ny, nz)
      -- Back faces, so the ribbon is visible from both sides.
      push(left1, -nx, -ny, -nz); push(left2, -nx, -ny, -nz)
      push(right1, -nx, -ny, -nz)
      push(right1, -nx, -ny, -nz); push(left2, -nx, -ny, -nz)
      push(right2, -nx, -ny, -nz)
    end
  end
  if #vertices == 0 then return nil end
  return lovr.graphics.newMesh(vertices)
end

-- Builds a double-sided mesh from flat nine-number triangles.
local function surface_mesh(representation)
  if not (lovr and lovr.graphics and lovr.graphics.newMesh) then
    return nil
  end
  local vertices = {}
  local triangles = representation.triangles or {}
  local function push(triangle, offset, nx, ny, nz)
    vertices[#vertices + 1] = {
      triangle[offset], triangle[offset + 1], triangle[offset + 2],
      nx, ny, nz, 0, 0,
    }
  end
  for index = 1, #triangles do
    local triangle = triangles[index]
    local ax = triangle[4] - triangle[1]
    local ay = triangle[5] - triangle[2]
    local az = triangle[6] - triangle[3]
    local bx = triangle[7] - triangle[1]
    local by = triangle[8] - triangle[2]
    local bz = triangle[9] - triangle[3]
    local nx = ay * bz - az * by
    local ny = az * bx - ax * bz
    local nz = ax * by - ay * bx
    local length = math.sqrt(nx * nx + ny * ny + nz * nz)
    if length == 0 then nx, ny, nz, length = 0, 1, 0, 1 end
    nx, ny, nz = nx / length, ny / length, nz / length
    push(triangle, 1, nx, ny, nz)
    push(triangle, 4, nx, ny, nz)
    push(triangle, 7, nx, ny, nz)
    push(triangle, 1, -nx, -ny, -nz)
    push(triangle, 7, -nx, -ny, -nz)
    push(triangle, 4, -nx, -ny, -nz)
  end
  if #vertices == 0 then return nil end
  return lovr.graphics.newMesh(vertices)
end

function Molecule.render(pass, time, width, height, state)
  state = state or {}
  local scene = state.scene
  if type(scene) ~= "table" or scene.type ~= "molecule" then
    return
  end

  if state.prepared_for ~= scene then
    state.prepared = Geometry.prepare(scene)
    state.prepared_for = scene
    state.distance = Geometry.camera_distance(scene)
    state.yaw = state.yaw or 0.6
    state.pitch = state.pitch or 0.25
  end

  local prepared = state.prepared
  local distance = state.distance or Geometry.camera_distance(scene)
  local yaw, pitch = state.yaw or 0.6, state.pitch or 0.25
  local cos_pitch = math.cos(pitch)
  local eye = vec3(
    distance * cos_pitch * math.sin(yaw),
    distance * math.sin(pitch),
    distance * cos_pitch * math.cos(yaw))

  pass:setProjection(1, mat4():perspective(math.rad(45),
    math.max(0.01, width / height), 0.1, 100000))
  pass:setViewPose(1, mat4():lookAt(eye, vec3(0, 0, 0)), true)
  pass:setDepthTest("gequal")
  pass:setShader(Shading.lit())

  for _, representation in ipairs(scene.representations or {}) do
    local bond_radius = representation.bond_radius or 0
    if bond_radius > 0 then
      for _, bond in ipairs(Geometry.bond_segments(prepared, representation)) do
        local first = prepared.atoms[bond.i]
        local second = prepared.atoms[bond.j]
        local color = Geometry.bond_color(first, second)
        set_color(pass, color)
        local _, normal, length = Geometry.bond_frame(first, second)
        if length > 0 then
          local offset = bond_radius * 2.2
          local count = (bond.order or 1) >= 2 and 2 or 1
          for line = 1, count do
            local shift = count == 1 and 0 or ((line == 1) and -offset or offset)
            local ox, oy, oz = normal[1] * shift, normal[2] * shift,
              normal[3] * shift
            pass:cylinder(
              vec3(first.x + ox, first.y + oy, first.z + oz),
              vec3(second.x + ox, second.y + oy, second.z + oz),
              bond_radius, false, nil, nil, 8)
          end
        end
      end
    end

    for _, index in ipairs(representation.atoms or {}) do
      local atom = prepared.atoms[index]
      if atom then
        local radius = Geometry.atom_radius(atom, representation)
        if radius > 0 then
          set_color(pass, atom.color)
          -- Pass:sphere(x, y, z, radius, angle, ax, ay, az, longitudes,
          -- latitudes); the numeric form avoids a quaternion.
          pass:sphere(atom.x, atom.y, atom.z, radius, 0, 0, 1, 0, 12, 8)
        end
      end
    end

    -- Isosurface meshes from chem.surface.
    if representation.triangles then
      local mesh = surface_mesh(representation)
      if mesh then
        set_color(pass, representation.color or { 0.72, 0.75, 0.80 }, 0.92)
        pass:draw(mesh)
      end
    end

    -- Cartoon ribbons: a triangle strip per segment when the Mesh API is
    -- available, otherwise the older two rails plus a rung per cross-section.
    if representation.segments then
      state.cartoon_meshes = state.cartoon_meshes or
        setmetatable({}, { __mode = "k" })
      for _, segment in ipairs(representation.segments) do
        local mesh = ribbon_mesh(segment)
        set_color(pass, segment.color or { 0.62, 0.65, 0.70 })
        if mesh then
          pass:draw(mesh)
        else
          local points = segment.points
          for quad = 1, segment.quads or 0 do
            local left1, right1 = points[2 * quad - 1], points[2 * quad]
            local left2, right2 = points[2 * quad + 1], points[2 * quad + 2]
            if left1 and right1 and left2 and right2 then
              local rail = 0.16
              pass:cylinder(vec3(left1[1], left1[2], left1[3]),
                vec3(left2[1], left2[2], left2[3]), rail, false, nil, nil, 6)
              pass:cylinder(vec3(right1[1], right1[2], right1[3]),
                vec3(right2[1], right2[2], right2[3]), rail, false, nil, nil, 6)
              pass:cylinder(vec3(left2[1], left2[2], left2[3]),
                vec3(right2[1], right2[2], right2[3]), rail * 0.6, false,
                nil, nil, 6)
            end
          end
        end
      end
    end
  end

  pass:setDepthTest()
  pass:setShader()
end

function Molecule.pointer(state, event)
  state = state or {}
  if event.type == "down" then
    state.dragging = true
  elseif event.type == "up" then
    state.dragging = false
  elseif event.type == "move" and state.dragging then
    state.yaw = (state.yaw or 0.6) + (event.dx or 0) * 0.01
    state.pitch = math.max(-1.4, math.min(1.4,
      (state.pitch or 0.25) + (event.dy or 0) * 0.01))
  elseif event.type == "wheel" then
    local scene = state.scene
    local base = scene and Geometry.camera_distance(scene) or 5
    state.distance = math.max(base * 0.5, math.min(base * 4,
      (state.distance or base) + (event.dy or 0) * base * 0.05))
  end
end

function Molecule.key(state, event)
  state = state or {}
  if event.key == "r" and event.pressed then
    state.distance = nil
    state.yaw, state.pitch = 0.6, 0.25
  end
end

function Molecule.resize(state, width, height)
  state = state or {}
  state.width = width
  state.height = height
end

return Molecule
