local t_insert = table.insert
---@class _KSceneInternal
local internal = {}
include("kscene/multiimesh.lua")(internal)
include("kscene/scenerender.lua")(internal)
include("kscene/scenehandle.lua")(internal)
local newHandle = internal.NewHandle

local function destroy(priv)
	local groups = priv.DrawGroups
	for i = 1,#groups do
		local multiMesh = groups[i].MultiMesh
		if IsValid(multiMesh) then multiMesh:Destroy() end
	end

	priv.Valid = false
end

local getPriv
---CLIENT<br/>
---Dynamically generated mesh data.
---@class KScene
---@overload fun(meshData: KMeshData): KScene
KScene,getPriv = KClass(function(meshData)
	local drawGroups = {}

	for _,meshVertexes,renderStyles,renderGroup in meshData:Iterator() do
		local multiMesh = internal.BuildMultiMeshFromTriangles(meshVertexes)

		t_insert(drawGroups,{
			MultiMesh = multiMesh,
			RenderStyles = renderStyles,
			RenderGroup = renderGroup,
		})
	end

	return {
		DrawGroups = drawGroups,
		Valid = true
	}
end,{ Destructor = function(priv) destroy(priv) end })

---CLIENT<br/>
---Returns whether this KScene is valid or not.
---@return boolean
function KScene:IsValid() return getPriv(self).Valid end

---CLIENT<br/>
---Destroys this KScene and frees its meshes from memory.
function KScene:Destroy() destroy(getPriv(self)) end

---CLIENT,STATIC<br/>
---Returns the total draw time for this frame of all currently rendering KScene handles.
function KScene.GetRenderTime() return internal.GetRenderTime() end

---CLIENT<br/>
---Returns a new handle to draw this KScene with.
---@param styleID? number
function KScene:GetDrawHandle(styleID)
	return newHandle(getPriv(self).DrawGroups,styleID)
end
