local t_insert = table.insert
---@class _KSceneInternal
local internal = {}
table.Inherit(internal,include("kscene/handle.lua"))
table.Inherit(internal,include("kscene/multiimesh.lua"))
table.Inherit(internal,include("kscene/scenerender.lua"))
local newHandle = internal.NewHandle
local addToRenderStack = internal.AddToRenderStack
local removeFromRenderStack = internal.RemoveFromRenderStack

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

	for _,meshVertexes,renderProperties,studioProperties in meshData:Iterator() do
		local multiMesh = internal.BuildMultiMeshFromTriangles(meshVertexes)

		t_insert(drawGroups,{
			MultiMesh = multiMesh,
			RenderProperties = renderProperties,
			StudioProperties = studioProperties,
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
function KScene:GetDrawHandle()
	local scenePriv = getPriv(self)

	local bones = {}
	local handle,handlePriv = newHandle(bones,removeFromRenderStack)
	local uid = handlePriv.UID
	local modelMatrix = handlePriv.ModelMatrix

	for _,drawGroup in pairs(scenePriv.DrawGroups) do
		local studioProperties = drawGroup.StudioProperties
		local multiMesh = drawGroup.MultiMesh
		local renderGroup = studioProperties:GetRenderGroup()

		---@cast drawGroup _KDrawGroup
		local function draw()
			--cant use a direct reference to the handle object here or memory leak
			if handlePriv.NoDraw then return end
			if not scenePriv.Valid then return end
			multiMesh:Draw(modelMatrix,bones)
		end

		addToRenderStack(uid,drawGroup.RenderProperties,studioProperties,renderGroup,draw)
	end

	return handle
end
