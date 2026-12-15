---@class _KMeshDataInternal
local internal = {}

---@class Vector
local v_meta = FindMetaTable("Vector")
local v_Dot = v_meta.Dot
local t_insert = table.insert

local function reflectPoint(point,origin,normal)
    local toPoint = point - origin
    local dot = v_Dot(toPoint,normal)
    return point - (normal * (2 * dot))
end

local function reflectVector(vec,normal)
    local dot = v_Dot(vec,normal)
    return vec - (normal * (2 * dot))
end

local function reflectMeshVertex(meshVertex,origin,normal)
    local binormal = meshVertex.binormal
    local tangent = meshVertex.tangent
    local color = meshVertex.color
    local userdata = meshVertex.userdata
    local weights = meshVertex.weights
    return
    {
        pos = reflectPoint(meshVertex.pos,origin,normal),
        normal = reflectVector(meshVertex.normal,normal),
        binormal = binormal and reflectVector(meshVertex.binormal,normal) or nil,
        tangent = tangent and reflectVector(meshVertex.tangent,normal) or nil,
        u = meshVertex.u,
        v = meshVertex.v,
        u1 = meshVertex.u1,
        v1 = meshVertex.v1,
        color = color and Color(color.r,color.g,color.b,color.a) or nil,
        userdata = userdata and table.Copy(meshVertex.userdata) or nil,
        weights = weights and table.Copy(meshVertex.weights) or nil,
    }
end

---@param meshVertexes MeshVertex[]
---@param origin Vector
---@param normal Vector
function internal.ReflectMesh(meshVertexes,origin,normal)
    local reflected = {}
    for i = 1,#meshVertexes,3 do
        t_insert(reflected,reflectMeshVertex(meshVertexes[i + 2],origin,normal))
        t_insert(reflected,reflectMeshVertex(meshVertexes[i + 1],origin,normal))
        t_insert(reflected,reflectMeshVertex(meshVertexes[i],origin,normal))
    end
    return reflected
end

return internal