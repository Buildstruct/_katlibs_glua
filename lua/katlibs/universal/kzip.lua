local SIGNATURE_LOCALFILEHEADER = 0x04034B50
local SIGNATURE_CENTRALDIRHEADER = 0x02014B50
local SIGNATURE_EOCD = 0x06054B50

local COMPRESSION_TYPE_NONE = 0
local COMPRESSION_TYPE_LMZA = 14

local getPriv
---SHARED<br/>
---Utility class for PKZIP file format.
---@class KZip
KZip,getPriv = KClass(function()
    return {}
end)

local function readDOSDateTime(stream)
    local time = stream:ReadUInt16()
    local date = stream:ReadUInt16()

    local seconds = bit.band(time,0x1F) * 2
    local minutes = bit.band(bit.rshift(time,5),0x3F)
    local hours = bit.band(bit.rshift(time,11),0x1F)

    local day = bit.band(date,0x1F)
    local month = bit.band(bit.rshift(date,5),0x0F)
    local year = bit.rshift(date,9) + 1980

    return {
        year = year,
        month = month,
        day = day,
        hour = hours,
        min = minutes,
        sec = seconds
    }
end

local function numToInt64(value)
    local bytes = {}
    for i = 1,8 do
        bytes[i] = string.char(value % 256)
        value = math.floor(value / 256)
    end
    return table.concat(bytes)
end

local function readFileHeader(stream)
    stream:Skip(4) --skip PKZIP version needed + general purpose flags

    local compressionMethod = stream:ReadUInt16()
    assert(compressionMethod == COMPRESSION_TYPE_NONE or
        compressionMethod == COMPRESSION_TYPE_LMZA,
        string.format("Zip is compressed with an algorithm unsupported by this library! (%i)",compressionMethod))

    local dateTime = readDOSDateTime(stream)

    stream:Skip(4) --skip CRC32 checksum

    local compressedSize = stream:ReadUInt32()
    local uncompressedSize = stream:ReadUInt32()

    local fileNameLength = stream:ReadUInt16()
    local extraFieldLength = stream:ReadUInt16()

    local fileName = stream:Read(fileNameLength)
    stream:Skip(extraFieldLength)

    ---@type string
    local fileData = stream:Read(compressedSize)
    if compressionMethod == COMPRESSION_TYPE_LMZA then
        assert(#fileData >= 9,"Invalid ZIP-LZMA properties.")
        local propSize = string.byte(fileData,3) + string.byte(fileData,4) * 256
        assert(propSize == 5,"Invalid ZIP-LZMA properties.")

        local lzmaPayload = string.sub(fileData,5,9) .. numToInt64(uncompressedSize) .. string.sub(fileData,10)
        local decompressedData = util.Decompress(lzmaPayload, uncompressedSize)
        assert(decompressedData,"Could not decompress ZIP-LZMA material")
        fileData = decompressedData
    end

    return {
        Path = fileName,
        Data = fileData,
        ModifyDate = dateTime,
    }
end

local function skipCentralDirectoryHeader(stream)
    stream:Skip(24) --skip version(2) + version(2) + flags(2) + method(2) + time(4) + crc(4) + csize(4) + usize(4)

    local fileNameLength = stream:ReadUInt16()
    local extraFieldLength = stream:ReadUInt16()
    local fileCommentLength = stream:ReadUInt16()
    local remainingFixedLength = 12 --skip: disk(2) + internal(2) + external(4) + offset(4)
    stream:Skip(remainingFixedLength + fileNameLength + extraFieldLength + fileCommentLength)
end

local function skipEndOfCentralDirectory(stream)
    stream:Skip(16) --skip disk number, entry counts, central directory size, and offset
    local commentLength = stream:ReadUInt16()
    stream:Skip(commentLength)
end

---SHARED<br/>
---Read all local file entries from a ZIP stream.
---@param stream KReadStream
---@param taskToken? KTaskToken
---@return KZip
function KZip.ReadFromStream(stream,taskToken)
    local zip = KZip()
    local priv = getPriv(zip)

    while true do
        local signature = stream:ReadUInt32()
        if signature == SIGNATURE_LOCALFILEHEADER then
            local file = readFileHeader(stream)
            if file.Path:sub(-1) ~= "/" then priv[file.Path] = file end
        elseif signature == SIGNATURE_CENTRALDIRHEADER then
            skipCentralDirectoryHeader(stream)
        elseif signature ~= SIGNATURE_EOCD then
            error("Failed to reach end of central directory header in PKZIP file format.")
        else
            skipEndOfCentralDirectory(stream)
            break
        end

        if taskToken then taskToken:YieldAndReportProgress(0) end
    end

    return zip
end

---SHARED<br/>
---Return the paths of all files in this archive.
---@return string[]
function KZip:GetFiles()
    local result = {}
    for path,_ in pairs(getPriv(self)) do
        table.insert(result,path)
    end
    return result
end

---SHARED<br/>
---Return file contents from this archive.
---@param localPath string
---@return string?
function KZip:Read(localPath)
    local file = getPriv(self)[localPath]
    if not file then return nil end
    return file.Data
end

---SHARED<br/>
---Return file contents from this archive.
---@param localPath string
---@return DateData?
function KZip:GetModifyDate(localPath)
    local file = getPriv(self)[localPath]
    if not file then return nil end
    return file.ModifyDate
end

---SHARED<br/>
---Gets an iterator function for the files in this archive.
---@param localPath? string
---@return fun(): path: string?, data: string?, modifyDate: DateData?
function KZip:Iterator(localPath)
    local priv = getPriv(self)
    local prefix = localPath
    if prefix == "" then prefix = nil end
    if prefix and prefix:sub(-1) ~= "/" then prefix = prefix .. "/" end

    local currentPath
    return function()
        while true do
            currentPath = next(priv,currentPath)
            if currentPath == nil then return nil end

            if prefix == nil or currentPath == localPath or currentPath:sub(1,#prefix) == prefix then
                local file = priv[currentPath]
                return currentPath,file.Data,file.ModifyDate
            end
        end
    end
end