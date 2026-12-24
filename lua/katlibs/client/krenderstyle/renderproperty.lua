local s_format = string.format
local util_TableToJSON = util.TableToJSON

---@class KVP_PropertyInfo
---@field PreRenderCall? function Called post-render to reset the renderstate.
---@field PreRenderCallParameters? any[] Parameters that will be passed into PostRenderCall post-render.
---@field PostRenderCall? function Called post-render to reset the renderstate.
---@field PostRenderParameters? any[] Parameters that will be passed into PostRenderCall post-render.

return function(internal)
    ---@class _KRenderStyleInternal
    internal = internal

    local function JSONToSequentialTable(json)
        local tab = util.JSONToTable(json)
        if not tab then error("Error deserializing JSON.") end

        local result = {}
        for k,v in pairs(tab) do
            result[tonumber(k)] = v
        end

        return result
    end

    local getPriv
    ---CLIENT<br/>
    ---Extendable readable and writable description of a rendering property.
    ---@class KRenderProperty
    KRenderProperty,getPriv = KClass()

    local meta = getPriv(KRenderProperty).GetObjectMeta()
    meta.__tostring = function(self)
        local priv = getPriv(self)
        return s_format("KRenderProperty(%s,%s)",priv.PropertyID,util_TableToJSON(priv.JsonParameters))
    end

    ---CLIENT<br/>
    ---Returns the property ID of this KRenderProperty.<br/>
    ---@return string
    function KRenderProperty:GetPropertyID()
        return getPriv(self).PropertyID
    end

    ---@class KRenderPropertyRegisterParams
    ---@field Version integer
    ---@field PropertyID string
    ---@field Constructor function

    local registeredProperties = {}
    local instantiate = getPriv(KRenderProperty).Instantiate
    ---CLIENT, STATIC<br/>
    ---Defines a new savable visual property that modifies a render call.<br/>
    --- - <b>Ensure all constructor arguments are JSON serializable!<b><br/>
    ---@param params KRenderPropertyRegisterParams
    ---@return fun(...): KRenderProperty
    function KRenderProperty.Register(params)
        local version = params.Version
        local propertyID = params.PropertyID
        local constructor = params.Constructor

        registeredProperties[propertyID] = {
            Constructor = constructor,
            Version = version,
        }

        return function(...)
            local propertyInfo = constructor(...)

            return instantiate({
                PropertyID = propertyID,
                JsonParameters = {...},
                PreRenderCall = propertyInfo.PreRenderCall,
                PreRenderCallParameters = propertyInfo.PreRenderCallParameters,
                PostRenderCall = propertyInfo.PostRenderCall,
                PostRenderParameters = propertyInfo.PostRenderParameters,
            })
        end
    end

    function internal.GetPreRenderCall(property)
        local priv = getPriv(property)
        return priv.PreRenderCall,priv.PreRenderCallParameters
    end

    function internal.GetPostRenderCall(property)
        local priv = getPriv(property)
        return priv.PostRenderCall,priv.PostRenderParameters
    end

    function internal.GetJSONParameters(property)
        return getPriv(property).JsonParameters
    end

    ---@param stream KWriteStream
    ---@param property KRenderProperty
    function internal.WritePropertyToStream(stream,property)
        local priv = getPriv(property)
        local propertyID = priv.PropertyID
        local registeredProperty = registeredProperties[propertyID]

        stream:WriteUInt16(registeredProperty.Version)
        stream:WriteString(propertyID)
        stream:WriteString(util_TableToJSON(priv.JsonParameters))
    end

    ---@param stream KReadStream
    ---@return KRenderProperty
    function internal.ReadPropertyFromStream(stream)
        local dataVersion = stream:ReadUInt16()
        local propertyID = stream:ReadString()
        local registeredProperty = registeredProperties[propertyID]
        assert(dataVersion <= registeredProperty.Version,"Data's version exceeds that of the loaded library. Please update.")

        local parameters = JSONToSequentialTable(stream:ReadString())

        local propertyInfo = registeredProperty.Constructor(unpack(parameters))
        return instantiate({
            PropertyID = propertyID,
            JsonParameters = parameters,
            PreRenderCall = propertyInfo.PreRenderCall,
            PreRenderCallParameters = propertyInfo.PreRenderCallParameters,
            PostRenderCall = propertyInfo.PostRenderCall,
            PostRenderParameters = propertyInfo.PostRenderParameters,
        })
    end
end