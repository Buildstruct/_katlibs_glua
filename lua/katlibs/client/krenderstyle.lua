local VERSION = 0
local SIGNATURE = 0x5250524B

local RENDERFUNCTION_TEMPLATE =
[[
%s

return function(drawCall,...)
%s
    drawCall(...)
%s
end
]]
local PARAMETER_LOCALIZATION = "local %s = Parameters.%s"
local FUNCTION_LOCALIZATION = "local %s = Functions.%s"
local FUNCTION_CALL = "    %s(%s)"

---@class _KRenderStyleInternal
local internal = {}
include("krenderstyle/renderproperty.lua")(internal)
include("krenderstyle/propertyimplementations.lua")
local GetJSONParameters = internal.GetJSONParameters
local GetPreRenderCall = internal.GetPreRenderCall
local GetPostRenderCall = internal.GetPostRenderCall
local WritePropertyToStream = internal.WritePropertyToStream
local ReadPropertyFromStream = internal.ReadPropertyFromStream

local t_count = table.Count
local t_concat = table.concat
local t_insert = table.insert
local t_sort = table.sort
local s_format = string.format
local util_TableToJSON = util.TableToJSON
local util_SHA256 = util.SHA256

local function compileRenderCall(env,localizations,context)
    if not context.Function then return end

    local relevantParams = {}

    local parameterEnv = env.Parameters
    for _,param in ipairs(context.Parameters or {}) do
        local paramName = s_format("P%i",t_count(parameterEnv))

        --Localize the parameter at the top of the file.
        t_insert(localizations,s_format(PARAMETER_LOCALIZATION,paramName,paramName))

        --Where to access the parameter during localization.
        parameterEnv[paramName] = param

        --Used for stringbuilding function call.
        t_insert(relevantParams,paramName)
    end

    local funcName = context.FunctionName

    --Localize the function at the top of the file
    t_insert(localizations,s_format(FUNCTION_LOCALIZATION,funcName,funcName))

    --Where to access the function during localization
    env.Functions[funcName] = context.Function

    --Call the function during runtime.
    local args = t_concat(relevantParams,",")
    t_insert(context.FunctionCalls,s_format(FUNCTION_CALL,funcName,args))
end

local getPriv
---CLIENT<br/>
---Container utility class for KRenderProperty representing a group of render properties that can
---be compiled into a wrapper function to apply visual properties for rendering.
---@class KRenderStyle
---@overload fun(properties?: KRenderProperty[]): KRenderStyle
KRenderStyle,getPriv = KClass(function(properties)
    if not istable(properties) then return end

    local priv = {}
    for _,property in pairs(properties) do
        priv[property:GetPropertyID()] = property
    end
    return priv
end)

---STATIC, CLIENT<br/>
---Adds a KRenderProperty to this KRenderStyle.<br/>
---Overrwites any existing properties with the same ID.
---@param property KRenderProperty
function KRenderStyle:Add(property)
    getPriv(self)[property:GetPropertyID()] = property
end

---STATIC, CLIENT<br/>
---Adds a KRenderProperty to this KRenderStyle if its ID is missing.<br/>
---No-op otherwise.<br/>
---@param property KRenderProperty
function KRenderStyle:Inherit(property)
    local priv = getPriv(self)
    local propertyID = property:GetPropertyID()
    if not priv[propertyID] then priv[propertyID] = property end
end

---STATIC, CLIENT<br/>
---Copies this KRenderStyle into a new object.
---@return KRenderStyle
function KRenderStyle:Copy()
    return KRenderStyle(getPriv(self))
end

---STATIC, CLIENT<br/>
---Writes a KRenderStyle to a KWriteStream.
---@param stream KWriteStream
---@param style KRenderStyle
function KRenderStyle.WriteToStream(stream,style)
    local priv = getPriv(style)

    stream:WriteUInt32(SIGNATURE)
    stream:WriteUInt16(VERSION)

    local count = table.Count(priv)
    stream:WriteUInt8(count)
    for _,property in pairs(priv) do
        WritePropertyToStream(stream,property)
    end
end

---STATIC, CLIENT<br/>
---Reads a KRenderStyle from a KReadStream.
---@param stream KReadStream
---@return KRenderStyle
function KRenderStyle.ReadFromStream(stream)
    assert(stream:ReadUInt32() == SIGNATURE,"Data does not match KRenderStyle signature.")
    assert(stream:ReadUInt16() <= VERSION,"Data's version exceeds that of the loaded library. Please update.")

    local new = KRenderStyle()
    local count = stream:ReadUInt8()

    for _ = 1,count do
        new:Add(ReadPropertyFromStream(stream))
    end

    return new
end

---STATIC, CLIENT<br/>
---Hashes the internal set of KRenderProperties, ordering irrelevant.<br/>
---Useful for grouping geometry data that have the same render properties.
function KRenderStyle:GetUniqueHash()
    local uniqueData = {}
    for _,property in pairs(getPriv(self)) do
        local propertyID = property:GetPropertyID()
        local json = util_TableToJSON(GetJSONParameters(property))
        t_insert(uniqueData,propertyID .. json)
    end
    t_sort(uniqueData)
    return util_SHA256(t_concat(uniqueData))
end

---STATIC, CLIENT<br/>
---Compiles multiple KRenderProperties into a single render function.
---@return fun(drawModel: function, params: ...)
function KRenderStyle:Compile()
    local env = {
        Parameters = {},
        Functions = {},
    }

    local localizations = {}
    local setupCalls = {}
    local cleanupCalls = {}

    local context = {}
    for _,property in pairs(getPriv(self)) do
        ---@cast property KRenderProperty
        local propertyID = property:GetPropertyID()
        local preRenderFunc,preRenderParams = GetPreRenderCall(property)
        local postRenderFunc,postRenderParams = GetPostRenderCall(property)

        context.FunctionName = "Setup" .. propertyID
        context.Function = preRenderFunc
        context.FunctionCalls = setupCalls
        context.Parameters = preRenderParams
        compileRenderCall(env,localizations,context)

        context.FunctionName = "Cleanup" .. propertyID
        context.Function = postRenderFunc
        context.FunctionCalls = cleanupCalls
        context.Parameters = postRenderParams
        compileRenderCall(env,localizations,context)
    end

    local code = s_format(RENDERFUNCTION_TEMPLATE,
        t_concat(localizations,"\n"),
        t_concat(setupCalls,"\n"),
        t_concat(cleanupCalls,"\n"))

    local getRenderFunc = CompileString(code,"KRenderStyle")
    assert(getRenderFunc)
    setfenv(getRenderFunc,env)
    return getRenderFunc()
end