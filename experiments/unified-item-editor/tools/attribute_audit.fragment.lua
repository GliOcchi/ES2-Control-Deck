        -- ATTRIBUTE_AUDIT_BEGIN: read-only reasons; never relax a write guard.
        function AttributeEditor.Describe(item,index)
            local attribute,state=inspect(item,index)
            if attribute then return true,nil end
            return false,state
        end
        function AttributeEditor.Audit(item)
            local rows={}
            local attrs=ReadProp(item,"Attributes")
            for i=1,math.min(length(attrs) or 0,64) do
                local a=ArrayAt(attrs,i);local v=ReadProp(a,"Value")
                local editable,reason=AttributeEditor.Describe(item,i)
                rows[#rows+1]=table.concat({tostring(i),tostring(FTextStr(ReadProp(a,"ItemAttributeID"))),
                    "valid="..tostring(Valid(a)),"base="..tostring(ReadProp(v,"BaseValue")),"min="..tostring(ReadProp(a,"MinValue")),
                    "max="..tostring(ReadProp(a,"MaxValue")),"roll="..tostring(ReadProp(a,"ValuePositionInRange")),
                    "modifiers="..tostring(length(ReadProp(v,"Modifiers"))),
                    editable and "editable" or tostring(reason or "Unknown range")}," | ")
            end
            local signature=table.concat(rows,"\n")
            if AttributeEditor.lastAudit~=signature and (AttributeEditor.auditCount or 0)<8 then
                AttributeEditor.lastAudit=signature;AttributeEditor.auditCount=(AttributeEditor.auditCount or 0)+1
                for _,row in ipairs(rows) do print("[ES2 Control Deck] ATTRIBUTE_AUDIT "..row.."\n") end
            end
        end
        -- ATTRIBUTE_AUDIT_END
