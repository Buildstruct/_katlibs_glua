local MAX_VERTS = 65535
local MAX_BONES = 52

---@class VMatrix
local vm_meta = FindMetaTable("VMatrix")
local vm_GetTranslation = vm_meta.GetTranslation
---@class IMesh
local im_meta = FindMetaTable("IMesh")
local im_DrawSkinned = im_meta.DrawSkinned
local im_IsValid = im_meta.IsValid
local im_Destroy = im_meta.Destroy
local c_PushModelMatrix = cam.PushModelMatrix
local c_PopModelMatrix = cam.PopModelMatrix
local r_ComputeLighting = render.ComputeLighting
local r_SetModelLighting = render.SetModelLighting
local mesh_Begin = mesh.Begin
local mesh_Position = mesh.Position
local mesh_Normal = mesh.Normal
local mesh_TexCoord = mesh.TexCoord
local mesh_TangentS = mesh.TangentS
local mesh_TangentT = mesh.TangentT
local mesh_UserData = mesh.UserData
local mesh_BoneData = mesh.BoneData
local mesh_Color = mesh.Color
local mesh_AdvanceVertex = mesh.AdvanceVertex
local mesh_End = mesh.End
local BOX_FRONT = BOX_FRONT
local BOX_BACK = BOX_BACK
local BOX_RIGHT = BOX_RIGHT
local BOX_LEFT = BOX_LEFT
local BOX_TOP = BOX_TOP
local BOX_BOTTOM = BOX_BOTTOM
local FRONT = Vector(1,0,0)
local BACK = Vector(-1,0,0)
local RIGHT = Vector(0,1,0)
local LEFT = Vector(0,-1,0)
local TOP = Vector(0,0,1)
local BOTTOM = Vector(0,0,-1)
local X = 1
local Y = 2
local Z = 3
local empty = {}

---@class MultiIMesh
local MultiIMesh = {}

local meta = {__index = MultiIMesh}
---@return MultiIMesh
local function newMultiIMesh()
    local self = setmetatable({},meta)
    self.Meshes = {}
    return self
end

local function getLighting(pos)
	local fr = r_ComputeLighting(pos,FRONT)
	local bk = r_ComputeLighting(pos,BACK)
	local rt = r_ComputeLighting(pos,RIGHT)
	local lt = r_ComputeLighting(pos,LEFT)
	local tp = r_ComputeLighting(pos,TOP)
	local bm = r_ComputeLighting(pos,BOTTOM)

	return
		fr[X],fr[Y],fr[Z],
		bk[X],bk[Y],bk[Z],
		rt[X],rt[Y],rt[Z],
		lt[X],lt[Y],lt[Z],
		tp[X],tp[Y],tp[Z],
		bm[X],bm[Y],bm[Z]
end

local function setLighting(pos)
	local frX,frY,frZ,bkX,bkY,bkZ,rtX,rtY,rtZ,ltX,ltY,ltZ,tpX,tpY,tpZ,bmX,bmY,bmZ = getLighting(pos)

	r_SetModelLighting(BOX_FRONT,frX,frY,frZ)
	r_SetModelLighting(BOX_BACK,bkX,bkY,bkZ)
	r_SetModelLighting(BOX_RIGHT,rtX,rtY,rtZ)
	r_SetModelLighting(BOX_LEFT,ltX,ltY,ltZ)
	r_SetModelLighting(BOX_TOP,tpX,tpY,tpZ)
	r_SetModelLighting(BOX_BOTTOM,bmX,bmY,bmZ)
end

local buffer = {}
local function getBoneSlice(allBones,offset)
    for i = 1,MAX_BONES do
        buffer[i] = nil
    end

    for i = 1,MAX_BONES do
        local idx = offset + i
        local bone = allBones[idx]
        if bone then buffer[i] = bone end
    end

    return buffer
end

function MultiIMesh:Draw(modelMatrix,bones)
    bones = bones or empty

    setLighting(vm_GetTranslation(modelMatrix))
	c_PushModelMatrix(modelMatrix)
    for i = 1,#self.Meshes do
        local entry = self.Meshes[i]
        local boneSlice = getBoneSlice(bones,entry.BoneOffset)
        im_DrawSkinned(entry.Mesh,boneSlice,true)
    end
    c_PopModelMatrix()
end

function MultiIMesh:IsValid()
    if #self.Meshes == 0 then return false end
    for i = 1,#self.Meshes do
        if not im_IsValid(self.Meshes[i].Mesh) then return false end
    end
    return true
end

function MultiIMesh:Destroy()
    for i = 1,#self.Meshes do
        im_Destroy(self.Meshes[i].Mesh)
    end
    self.Meshes = {}
end

local function getMaxBoneOfTri(tri)
    local maxBone = 0
    for i = 1,#tri do
        local vert = tri[i]
        if vert.weights then
            for j = 1,#vert.weights do
                local w = vert.weights[j]
                if w.bone > maxBone then
                    maxBone = w.bone
                end
            end
        end
    end
    return maxBone
end

local function buildMeshChunk(verts,offset)
    local mesh = Mesh(nil,2)
    mesh_Begin(mesh,MATERIAL_TRIANGLES,#verts)

    for i = 1,#verts do
        local vert = verts[i]

        mesh_Position(vert.pos)
        mesh_Normal(vert.normal)
        mesh_TexCoord(0,vert.u,vert.v)

        if vert.binormal then mesh_TangentS(vert.binormal) end
        if vert.tangent then mesh_TangentT(vert.tangent) end

        if vert.userdata then
            mesh_UserData(vert.userdata[1],vert.userdata[2],vert.userdata[3],vert.userdata[4])
        end

        if vert.weights then
            for _,weight in pairs(vert.weights) do
                local adjustedBone = weight.bone - offset
                mesh_BoneData(0,adjustedBone,weight.weight)
                mesh_BoneData(1,adjustedBone,0)
            end
        end

        mesh_Color(255,255,255,255)
        mesh_AdvanceVertex()
    end

    mesh_End()
    return mesh
end

---@class _KSceneInternal
local internal = {}

function internal.BuildMultiMeshFromTriangles(vertexes)
    local multiMesh = newMultiIMesh()
    local boneBuckets = {}

    for i = 1,#vertexes,3 do
        local tri = {vertexes[i],vertexes[i+1],vertexes[i+2]}
        local maxBone = getMaxBoneOfTri(tri)
        local offset = math.floor((maxBone - 1) / MAX_BONES) * MAX_BONES

        if not boneBuckets[offset] then
            boneBuckets[offset] = {vertexes = {}}
        end
        table.insert(boneBuckets[offset].vertexes,tri[1])
        table.insert(boneBuckets[offset].vertexes,tri[2])
        table.insert(boneBuckets[offset].vertexes,tri[3])
    end

    for offset,v in pairs(boneBuckets) do
        local verts = v.vertexes
        for i = 1,#verts,MAX_VERTS do
            local chunk = {}
            local endIdx = math.min(i + MAX_VERTS - 1,#verts)

            for j = i,endIdx do
                table.insert(chunk,verts[j])
            end

            local mesh = buildMeshChunk(chunk,offset)
            table.insert(multiMesh.Meshes,{Mesh = mesh,BoneOffset = offset})
        end
    end

    return multiMesh
end

return internal