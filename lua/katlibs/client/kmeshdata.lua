local VERSION = 0
local SIGNATURE = 0x5349564B

---Garry's mod datatype for holding triangle data.<br/>
---https://wiki.facepunch.com/gmod/Structures/MeshVertex
---@class MeshVertex
---@field pos Vector
---@field u number
---@field v number
---@field normal Vector
---@field binormal Vector?
---@field tangent Vector?
---@field color Color?
---@field u1 number?
---@field v1 number?
---@field userdata number[]?
---@field weights BoneWeight[]?

---@class VMatrix
local vm_meta = FindMetaTable("VMatrix")
local vm_Identity = vm_meta.Identity
local vm_SetTranslation = vm_meta.SetTranslation
local vm_SetAngles = vm_meta.SetAngles
local vm_SetScale = vm_meta.SetScale
local vm_Invert = vm_meta.Invert
---@class _KMeshDataInternal
local internal = {}
table.Inherit(internal,include("kmeshdata/meshdatasplit.lua"))
table.Inherit(internal,include("kmeshdata/meshdatareflect.lua"))
table.Inherit(internal,include("kmeshdata/meshdatastream.lua"))
table.Inherit(internal,include("kmeshdata/studioconverter.lua"))
local roundVector = internal.RoundVector
local modelExists = internal.ModelExists
local getCorrectedModelMeshes = internal.GetCorrectedModelMeshes
local splitMesh = internal.SplitMesh
local reflectMesh = internal.ReflectMesh
local writeMesh = internal.WriteMesh
local readMesh = internal.ReadMesh
local t_insert = table.insert

local DEFAULT_STYLES
hook.Add("KatLibsLoaded","KMeshUtils",function()
    local defaultStyle = KRenderStyle()
    defaultStyle:Add(KRenderProperty.ModelMaterialOverride("models/debug/debugwhite"))
    DEFAULT_STYLES = {defaultStyle}
end)

---@param renderStyles KRenderStyle[]
local function getStyleGroupHash(renderStyles,renderGroup)
    local hashes = {}
    for i,style in ipairs(renderStyles) do
        hashes[i] = KRenderStyle.GetUniqueHash(style) .. renderGroup
    end
    table.sort(hashes)
    return util.SHA256(table.concat(hashes))
end

---@param renderStyles KRenderStyle[]
---@param renderGroup number
local function getOrAddRenderStyleGroup(priv,renderStyles,renderGroup)
    local hash = getStyleGroupHash(renderStyles,renderGroup)
    local destination = priv[hash]

    if not destination then
        destination = {
            MeshVertexes = {},
            RenderStyles = renderStyles,
            RenderGroup = renderGroup,
        }
        priv[hash] = destination
    end

    return destination
end

---@param meshVertexes MeshVertex[]
---@param renderStyles KRenderStyle[]
---@param renderGroup number
local function addMeshVertexes(priv,meshVertexes,renderStyles,renderGroup)
    local destination = getOrAddRenderStyleGroup(priv,renderStyles,renderGroup)
    local mesh = destination.MeshVertexes
    for _,meshVertex in ipairs(meshVertexes) do
        t_insert(mesh,meshVertex)
    end
end

local normalMatrix = Matrix()
local modelMatrix = Matrix()
local clipMatrix = Matrix()
---@param modelData KModelData
---@param overrideBoneIndex integer?
---@param overrideStyles KRenderStyle[]?
local function addModelMesh(priv,modelData,overrideBoneIndex,overrideStyles)
    local modelPos = modelData:GetPos()
    local modelAngles = modelData:GetAngles()
    local modelScale = modelData:GetScale()
    local modelPath = modelData:GetModel()
    local modelRenderStyles = overrideStyles or {modelData:GetRenderStyle()}
    local modelRenderGroup = modelData:GetRenderGroup() or RENDERGROUP_BOTH

    vm_Identity(normalMatrix)
    vm_SetAngles(normalMatrix,modelAngles)

    vm_Identity(modelMatrix)
    vm_SetTranslation(modelMatrix,modelPos)
    vm_SetAngles(modelMatrix,modelAngles)
    vm_SetScale(modelMatrix,modelScale)

    vm_Identity(clipMatrix)
    vm_SetScale(clipMatrix,modelScale)
    vm_Invert(clipMatrix)

    if not modelExists(modelPath) then return end

    local meshVertexesByMaterial = getCorrectedModelMeshes(modelPath)
    for material,meshVertexes in pairs(meshVertexesByMaterial) do
        local renderStyles = {}
        for i,style in ipairs(modelRenderStyles) do
            local copy = style:Copy()
            style:Inherit(KRenderProperty.ModelMaterialOverride(material))
            renderStyles[i] = copy
        end

        for _,clip in pairs(modelData:GetClips()) do
            local clipOrigin = clipMatrix * clip.Pos
            local clipNormal = clip.Normal
            clipNormal = Vector(clipNormal.x * modelScale.x,clipNormal.y * modelScale.y,clipNormal.z * modelScale.z)
            _,meshVertexes = splitMesh(meshVertexes,clipOrigin,clipNormal)
        end

        for _,meshVertex in ipairs(meshVertexes) do
            meshVertex.pos = roundVector(modelMatrix * meshVertex.pos)
            meshVertex.normal = roundVector(normalMatrix * meshVertex.normal)
            meshVertex.binormal = meshVertex.binormal and roundVector(normalMatrix * meshVertex.binormal)
            meshVertex.tangent = meshVertex.tangent and roundVector(normalMatrix * meshVertex.tangent)
            --TODO: Support the model's native bone in the future.
            meshVertex.weights = overrideBoneIndex and {{bone = overrideBoneIndex, weight = 1}}
        end

        addMeshVertexes(priv,meshVertexes,renderStyles,modelRenderGroup)
    end
end

local getPriv
---CLIENT<br/>
---Serializable mesh datatype and mesh utility class.
---@class KMeshData
---@overload fun() : KMeshData
KMeshData,getPriv = KClass(function() end)

do --methods
    ---CLIENT<br/>
    ---Add MeshVertex objects to this KMeshData.
    ---@param meshVertexes MeshVertex[]
    ---@param styles? {[integer]: KRenderStyle}
    ---@param renderGroup? number
    function KMeshData:AddMeshVertexes(meshVertexes,styles,renderGroup)
        if not styles then styles = DEFAULT_STYLES end
        if not renderGroup then renderGroup = RENDERGROUP_BOTH end

        local priv = getPriv(self)
        addMeshVertexes(priv,meshVertexes,styles,renderGroup)
    end

    ---CLIENT<br/>
    ---Converts a KModelData into MeshVertex objects and adds them to this KMeshData.
    ---@param modelData KModelData
    ---@param overrideBoneIndex? integer
    ---@param overrideStyles? KRenderStyle[]
    function KMeshData:AddModelMesh(modelData,overrideBoneIndex,overrideStyles)
        addModelMesh(getPriv(self),modelData,overrideBoneIndex,overrideStyles)
    end

    ---CLIENT<br/>
    ---Returns an iterator for the MeshVertexes.
    function KMeshData:Iterator()
        local priv = getPriv(self)

        local itr = 0
        local currKey = nil
        local current = nil
        ---@type fun(): itr: integer?, meshVertexes: MeshVertex[]?, renderStyles: KRenderStyle[]?, renderGroup: number?
        return function()
            itr = itr + 1
            currKey,current = next(priv,currKey)
            if current == nil then return nil,nil,nil,nil end
            return itr,current.MeshVertexes,current.RenderStyles,current.RenderGroup
        end
    end

    ---CLIENT<br/>
    ---Returns the current vertex count of the mesh.
    function KMeshData:GetVertexCount()
        local priv = getPriv(self)

        local total = 0
        for _,renderPropertyGroup in pairs(priv) do
            total = total + #renderPropertyGroup.MeshVertexes
        end

        return total
    end

    ---CLIENT<br/>
    ---Combines another MeshData into this one.
    ---@param other KMeshData
    function KMeshData:Add(other)
        local priv = getPriv(self)
        for _,meshVertexes,renderStyles,renderGroup in other:Iterator() do
            addMeshVertexes(priv,meshVertexes,renderStyles,renderGroup)
        end
    end

    ---CLIENT<br/>
    ---Splits the entire mesh along a plane.
    ---@param origin Vector
    ---@param normal Vector
    function KMeshData:SplitMesh(origin,normal)
        local priv = getPriv(self)
        for _,data in pairs(priv) do
            _,data.MeshVertexes = splitMesh(data.MeshVertexes,origin,normal)
        end
    end

    ---CLIENT<br/>
    ---Reflects the entire mesh across a plane.
    ---@param origin Vector
    ---@param normal Vector
    function KMeshData:ReflectMesh(origin,normal)
        local priv = getPriv(self)
        for _,data in pairs(priv) do
            data.MeshVertexes = reflectMesh(data.MeshVertexes,origin,normal)
        end
    end
end

do --static functions
    ---CLIENT, STATIC<br/>
    ---Write KMeshData to a stream.
    ---@param stream KWriteStream
    ---@param meshData KMeshData
	---@param taskToken KTaskToken?
    function KMeshData.WriteToStream(stream,meshData,taskToken)
        local priv = getPriv(meshData)

        stream:WriteUInt32(SIGNATURE)
        stream:WriteUInt16(VERSION)

        local meshCount = table.Count(priv)
        stream:WriteUInt8(meshCount)

        local i = 0
        for _,data in pairs(priv) do
            stream:WriteUInt8(data.RenderGroup)

            local styleCount = #data.RenderStyles
            stream:WriteUInt8(styleCount)
            for _,style in pairs(data.RenderStyles) do
                KRenderStyle.WriteToStream(stream,style)
            end

            writeMesh(stream,data.MeshVertexes,taskToken and taskToken:GetChildToken())

            i = i + 1
            if taskToken then taskToken:YieldAndReportProgress(i / meshCount) end
        end
    end

    ---CLIENT, STATIC<br/>
    ---Read KMeshData from a stream.
    ---@param stream KReadStream
	---@param taskToken KTaskToken?
    ---@return KMeshData
    function KMeshData.ReadFromStream(stream,taskToken)
        assert(stream:ReadUInt32() == SIGNATURE,"Data does not match KMeshData signature.")
        assert(stream:ReadUInt16() <= VERSION,"Data's version exceeds that of the loaded library. Please update.")

		local new = KMeshData()
        local priv = getPriv(new)

        local meshCount = stream:ReadUInt8()
        for i = 1,meshCount do
            local renderGroup = stream:ReadUInt8()
            local styleCount = stream:ReadUInt8()
            local renderStyles = {}
            for j = 1,styleCount do
                renderStyles[j] = KRenderStyle.ReadFromStream(stream)
            end

            local destination = getOrAddRenderStyleGroup(priv,renderStyles,renderGroup)
            destination.MeshVertexes = readMesh(stream,taskToken and taskToken:GetChildToken())

            if taskToken then taskToken:YieldAndReportProgress(i / meshCount) end
        end

		return new
    end
end
