---CLIENT<br/>
---Forces all future draw operations to use a specific IMaterial.
---@type fun(materialName: string) : KRenderProperty
KRenderProperty.ModelMaterialOverride = KRenderProperty.Register({
    Version = 0,
    PropertyID = "ModelMaterialOverride",
    Constructor = function(materialName)
        return {
            PreRenderCall = render.ModelMaterialOverride,
            PreRenderCallParameters = {Material(materialName)},
            PostRenderCall = render.ModelMaterialOverride,
        }
    end,
})

---CLIENT<br/>
---Sets the color modulation for upcoming render operations, such as rendering models.
---@type fun(red: number, green: number, blue: number) : KRenderProperty
KRenderProperty.ColorModulation = KRenderProperty.Register({
    Version = 0,
    PropertyID = "ColorModulation",
    Constructor = function(red,green,blue)
        return {
            PreRenderCall = render.SetColorModulation,
            PreRenderCallParameters = {red,green,blue},
            PostRenderCall = render.SetColorModulation,
            PostRenderParameters = {1,1,1},
        }
    end,
})

---CLIENT<br/>
---Sets the alpha blending (or transparency) for upcoming render operations.
---@type fun(alpha: number) : KRenderProperty
KRenderProperty.Blend = KRenderProperty.Register({
    Version = 0,
    PropertyID = "Blend",
    Constructor = function(alpha)
        return {
            PreRenderCall = render.SetBlend,
            PreRenderCallParameters = {alpha},
        }
    end,
})

---CLIENT<br/>
---Suppresses or enables any engine lighting for any upcoming render operation.
---@type fun() : KRenderProperty
KRenderProperty.SuppressEngineLighting = KRenderProperty.Register({
    Version = 0,
    PropertyID = "SuppressEngineLighting",
    Constructor = function()
        return {
            PreRenderCall = render.SuppressEngineLighting,
            PreRenderCallParameters = {true},
            PostRenderCall = render.SuppressEngineLighting,
            PostRenderParameters = {false},
        }
    end,
})