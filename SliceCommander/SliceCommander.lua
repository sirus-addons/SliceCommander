SliceCommander = LibStub("AceAddon-3.0"):NewAddon("SliceCommander", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("SliceCommander")
local SC = {}
SliceCommander.runtime = SC

SliceCommander.fontPath = GetLocale() == "ruRU" and STANDARD_TEXT_FONT or "Interface\\AddOns\\SliceCommander\\Fonts\\FRIZQT__.ttf"
local points = {TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true}

function SliceCommander:RestorePosition()
	local cfg = SC.SET
	local anchor = _G[cfg.relativeTo]
	if type(anchor) ~= "table" or not anchor.GetCenter or anchor == SliceCommanderFrame or anchor == VTimerEnergy then
		anchor = UIParent
	end
	SliceCommanderFrame:ClearAllPoints()
	SliceCommanderFrame:SetPoint(points[cfg.point] and cfg.point or "TOP", anchor,
		points[cfg.relativePoint] and cfg.relativePoint or "TOP", tonumber(cfg.xOfs) or 0, tonumber(cfg.yOfs) or -300)
end

function SliceCommander:MoveStart()
	if not SC.SET.IsLocked and not InCombatLockdown() then
		SliceCommanderFrame:StartMoving()
		self.moving = true
	end
end

function SliceCommander:MoveStop()
	if not self.moving then return end
	self.moving = nil
	SliceCommanderFrame:StopMovingOrSizing()
	SliceCommanderFrame:SetUserPlaced(false)
	local point, relative, relativePoint, x, y = SliceCommanderFrame:GetPoint()
	SC.SET.point, SC.SET.relativePoint, SC.SET.xOfs, SC.SET.yOfs = point, relativePoint, x, y
	SC.SET.relativeTo = relative and relative:GetName() or "UIParent"
end

function SliceCommander:BarTexture()
	return SliceCommander_BarTextures[SC.SET.BarTexture] or SliceCommander_BarTextures.Smooth
end

function SliceCommander:SoundTest(name)
	if SliceCommander_Sounds[name] and SliceCommander_Sounds[name] ~= "" and SliceCommander_Sounds[name] ~= nil then
		PlaySoundFile( SliceCommander_Sounds[name])
	end
end

function SliceCommander:Sound(saved)
	if not self.silent and (not SC.SET.SoundCombat or UnitAffectingCombat("player")) then
		self:SoundTest(SC.SET[saved])
	end
end

local anchors = {}
local function byPosition(a, b)
	local left, right = tonumber(SC.SET.Pos[a]) or 0, tonumber(SC.SET.Pos[b]) or 0
	if left == right then return a < b end
	return math.abs(left) < math.abs(right) or (math.abs(left) == math.abs(right) and left < right)
end

function SliceCommander:ChangeAnchor()
	if not self.ready then return end
	self.layoutDirty = false
	wipe(anchors)
	for key, bar in pairs(SC.BARS) do
		if bar.obj:IsShown() then anchors[#anchors + 1] = key end
	end
	table.sort(anchors, byPosition)
	local top, bottom = VTimerEnergy, VTimerEnergy
	local margin = SC.SET.BarMargin * SC.V.pxH
	for _, key in ipairs(anchors) do
		local frame = SC.BARS[key].obj
		frame:ClearAllPoints()
		if (tonumber(SC.SET.Pos[key]) or 0) < 0 then
			frame:SetPoint("BOTTOMRIGHT", top, "TOPRIGHT", 0, margin)
			top = frame
		else
			frame:SetPoint("TOPRIGHT", bottom, "BOTTOMRIGHT", 0, -margin)
			bottom = frame
		end
	end
end

local kickName = GetSpellInfo(1766)
function SliceCommander:COMBAT_LOG_EVENT_UNFILTERED(event, timestamp, subevent, hideCaster, source, sourceName, sourceFlags, sourceRaidFlags, target, targetName, targetFlags, targetRaidFlags, spellID, spellName)
	if subevent ~= "SPELL_INTERRUPT" or not SC.SET.kickEnable or not source or source ~= UnitGUID("player") then return end
	if spellID ~= 1766 and (not kickName or spellName ~= kickName) then return end
	local message = SC.SET.kickMessage
	if type(message) == "string" and #message <= 255 and message:find("%S") and not message:find("[\r\n]") then
		SendChatMessage(message, "SAY")
	end
end

function SliceCommander:UNIT_COMBO_POINTS(event, unit)
	if not unit or unit == "player" then self:SetComboPts() end
end

function SliceCommander:UNIT_POWER(event, unit, power)
	if unit ~= "player" then return end
	if power == "COMBO_POINTS" then self:SetComboPts() end
	if power == "ENERGY" or power == SPELL_POWER_ENERGY or not power then self:Energy() end
end

function SliceCommander:PLAYER_TARGET_CHANGED()
	for _, bar in pairs(SC.BARS) do
		if bar.type == 2 then
			bar.observed = nil
			self:HideBar(bar)
		end
	end
	SC.OTHER.HEALTH.obj:Hide()
	self.targetDirty, self.threatDirty, self.newTarget = true, true, true
	self:SetComboPts()
	self:UNIT_HEALTH(nil, "target")
end

function SliceCommander:CheckGCD(spell)
	local bar = SC.OTHER.AS
	if not SC.SET.displayGCD then
		bar.expire = nil
		bar.obj:Hide()
		return
	end
	local start, duration = GetSpellCooldown(61304)
	if spell and (not duration or duration <= 0 or duration > 1.5) then
		start, duration = GetSpellCooldown(spell)
	end
	if start and duration and duration > 0 and duration <= 1.5 and start + duration > GetTime() then
		bar.expire = start + duration
		bar.obj:SetMinMaxValues(0, duration)
		bar.obj:Show()
		self:GCD()
	end
end

function SliceCommander:UNIT_SPELLCAST_START(event, unit, spell, rank, castID, spellID)
	if unit == "player" then self:CheckGCD(tonumber(spellID) or spell) end
end

function SliceCommander:SPELL_UPDATE_COOLDOWN()
	self.cooldownDirty = true
	self:CheckGCD()
end

function SliceCommander:SetComboPts()
	local bar = SC.BARS.CP
	local target = UnitGUID("target")
	local count = target and GetComboPoints("player", "target") or 0
	count = math.max(0, math.min(5, count or 0))
	local visible = count > 0 and SC.SET.display.CP
	local value = visible and count or 0
	if bar.expire ~= value then self.layoutDirty = true end
	bar.target, bar.expire = target, value
	SliceCommander_Combo:SetText(count > 0 and count or "")
	bar.obj.comboText:SetText(visible and value or "")
	for i, combo in ipairs(bar.obj.combos) do
		if i <= value then combo:Show() else combo:Hide() end
	end
	if visible then
		bar.obj:Show()
		if value < 3 then
			SC.BarFont2:SetShadowColor(0, 0, 0, 1)
			SC.BarFont2:SetTextColor(213/255, 200/255, 184/255, 1)
		else
			SC.BarFont2:SetShadowColor(0, 0, 0, 0)
			SC.BarFont2:SetTextColor(0, 0, 0, 1)
		end
	else
		bar.obj:Hide()
	end
end

function SliceCommander:OnDisable()
	self:UnregisterAllEvents()
	if not self.ready then return end
	if SliceCommanderFrame.UnregisterCustomEvent then
		SliceCommanderFrame:UnregisterCustomEvent("PLAYER_TALENT_UPDATE_EX")
	end
	self:MoveStop()
	self.ready = false
	SliceCommanderFrame:Hide()
	VTimerEnergy:Hide()
	for _, bar in pairs(SC.BARS) do bar.obj:Hide() end
	for _, bar in pairs(SC.OTHER) do bar.obj:Hide() end
end

function SliceCommander:NewFrame(color)
	local f = CreateFrame("StatusBar", nil, UIParent)

	f:SetStatusBarTexture(SliceCommander:BarTexture())
	f:SetValue(0)

	f:SetBackdrop(SC.Backdrop)
	f:SetBackdropBorderColor(unpack(SC.V.wColor))
	f:SetBackdropColor(unpack(SC.V.bColor))
	f:SetFrameStrata("MEDIUM")

	-- text on the right --
	f.text = f:CreateFontString(nil, nil, "GameFontWhite")
	f.text:SetFontObject(SC.BarFont1)
	f.text:SetWidth(120*SC.V.pxW)
	f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5*SC.V.pxW, 0)
	f.text:SetJustifyH("RIGHT")

	f.iconBackground = f:CreateTexture(nil, "BACKGROUND")
	f.iconBackground:SetPoint("RIGHT", f, "LEFT", -2*SC.V.pxW, 0)
	f.iconBackground:SetTexture(unpack(SC.V.bColor))

	f.icon = f:CreateTexture(nil, "OVERLAY")
	f.icon:SetPoint("CENTER", f.iconBackground, "CENTER", 0, 0)
	f.icon:SetTexCoord(.08, .92, .08, .92)

	-- text on the left --
	f.text2 = f:CreateFontString(nil, nil, nil)
	f.text2:SetPoint("TOPLEFT", f, "TOPLEFT", 2*SC.V.pxW, 0)
	f.text2:SetFontObject(SC.BarFont1)
	f.text2:SetWidth(120*SC.V.pxW)
	f.text2:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.text2:SetJustifyH("CENTER")

	f:SetStatusBarColor(unpack(color))
	f.border = SliceCommander:tukSkin(f, false)
	f.iconBorder = SliceCommander:tukSkin(f, f.icon)
	f:Hide()

	return f

end

function SliceCommander:CPFrame()
	local f = CreateFrame("StatusBar", nil, UIParent)

	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	f.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
	f:SetFrameStrata("MEDIUM")

	f.combos = {}

	for i = 1, 5 do
		local combo = CreateFrame("Frame", nil, f)
		combo.bg = combo:CreateTexture(nil, "BACKGROUND")
		combo.bg:SetAllPoints(combo)
		combo.bg:SetTexture("Interface\\AddOns\\SliceCommander\\Images\\solid.tga")
		combo.border = SliceCommander:tukSkin(combo, false)
		combo:Hide()
		f.combos[i] = combo
	end

	f.overlay = CreateFrame("Frame", nil, f)
	f.overlay:SetAllPoints(f)

	f.comboText = f.overlay:CreateFontString(nil, "OVERLAY")
	f.comboText:SetFontObject(SC.BarFont2)
	f.comboText:SetWidth(120*SC.V.pxW)
	f.comboText:SetJustifyH("CENTER")
	f.comboText:SetAllPoints(f.overlay)

	f:Hide()
	return f

end

function SliceCommander:NewPoisonFrame(point, relativePoint, x, y)
	local f = CreateFrame("StatusBar", nil, UIParent)
	f:SetHeight(2*SC.V.pxH)
	f:SetFrameLevel(2)
	f:SetStatusBarTexture(SliceCommander:BarTexture())
	f:SetStatusBarColor(64/255, 167/255, 64/255)
	f:SetMinMaxValues(0, 3600*1000)
	f:SetFrameStrata("MEDIUM")
	f:Hide()
	f:SetBackdrop({
		bgFile="Interface\\AddOns\\SliceCommander\\Images\\solid.tga",
		edgeFile="",
		tile=true, tileSize=1, edgeSize=0,
		insets={left=0, right=0, top=0, bottom=0}
	})
	local r,v,b = unpack(SC.V.bColor)
	f:SetBackdropBorderColor(unpack(SC.V.wColor))
	f:SetBackdropColor(r,v,b,0)
	f:SetPoint(point, VTimerEnergy, relativePoint, x, y)
	return f
end

function SliceCommander:CreateMoveFrame()
	CreateFrame('Frame', 'SliceCommanderFrame', UIParent)
	SliceCommanderFrame:SetToplevel(true)
	SliceCommanderFrame:EnableMouse(false)
	SliceCommanderFrame:SetMovable(true)
	SliceCommanderFrame:SetWidth(28*SC.V.pxW)
	SliceCommanderFrame:SetHeight(28*SC.V.pxH)
	self:RestorePosition()
	SliceCommanderFrame:SetBackdrop(SC.Backdrop)
	SliceCommanderFrame:SetBackdropColor(0.7,0.2,0.2,1)
	SliceCommanderFrame:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then self:MoveStart() end end)
	SliceCommanderFrame:SetScript("OnMouseUp",function () SliceCommander:MoveStop() end)
	SliceCommanderFrame:SetScript("OnUpdate", function(_, elapsed) self:OnUpdate(elapsed) end)
end

function SliceCommander:CreateEnergyFrame()
	CreateFrame('StatusBar', 'VTimerEnergy', UIParent)
	VTimerEnergy:SetSize(200*SC.V.pxW,20*SC.V.pxH)
	VTimerEnergy:SetMinMaxValues(0,100)
	VTimerEnergy:SetPoint('TOPLEFT', SliceCommanderFrame, 'TOPRIGHT', 0, 0)
	VTimerEnergy:SetFrameLevel(1)
	VTimerEnergy:SetMinMaxValues(0, self:MaxEnergy())
	VTimerEnergy:SetBackdrop(SC.Backdrop)
	VTimerEnergy:SetBackdropBorderColor(unpack(SC.V.wColor))
	VTimerEnergy:SetBackdropColor(unpack(SC.V.bColor))
	VTimerEnergy:SetStatusBarTexture(SliceCommander:BarTexture())
	VTimerEnergy:SetFrameStrata("MEDIUM")
	VTimerEnergy:SetFrameLevel(1)
	VTimerEnergy:SetStatusBarColor(234/255, 234/255, 234/255)
	VTimerEnergy.border = SliceCommander:tukSkin(VTimerEnergy, false)
	if SC.SET.HideEnergy then
		VTimerEnergy:Hide()
	else
		VTimerEnergy:Show()
	end

	VTimerEnergy:CreateFontString('VTimerEnergyTxt', 'OVERLAY', 'GameFontWhite')
	VTimerEnergyTxt:SetJustifyH("RIGHT")
	VTimerEnergyTxt:SetSize(49*SC.V.pxW,20*SC.V.pxH)
	VTimerEnergyTxt:SetPoint('RIGHT', VTimerEnergy, 'RIGHT', -5*SC.V.pxW, 0)
	SC.EnergyFont = SliceCommander:NewFont("VTimerFont", 17, 0.7, 1, 1, 1)
	VTimerEnergyTxt:SetFontObject(SC.EnergyFont)
end

function SliceCommander:CreateComboText()
	VTimerEnergy:CreateFontString('SliceCommander_Combo', 'OVERLAY', 'GameFontWhite')
	SliceCommander_Combo:SetJustifyH("LEFT")
	SliceCommander_Combo:SetSize(20*SC.V.pxW,20*SC.V.pxH)
	SliceCommander_Combo:SetPoint('TOPLEFT', VTimerEnergy, 'TOPLEFT', 5*SC.V.pxW, 0)
	SC.ComboFont = SliceCommander:NewFont("VTimerFont1O", 17, 0.2, 0, 0, 0)
	SliceCommander_Combo:SetFontObject(SC.ComboFont)
end

function SliceCommander:CreateSpark()
	for i = 1, 3 do
		SC.Spark[i] = VTimerEnergy:CreateTexture(nil, 'OVERLAY')
		SC.Spark[i]:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
		SC.Spark[i]:SetBlendMode('ADD')
		SC.Spark[i]:SetSize(5*SC.V.pxW,20*SC.V.pxH)
	end
end

function SliceCommander:CreateCore()
	SliceCommander:CreateMoveFrame()
	SliceCommander:CreateEnergyFrame()
	SliceCommander:CreateComboText()
	SliceCommander:CreateSpark()
end

function SliceCommander:NewTickArray(BAR)
	for i = 1, 3 do
		BAR['tick']['obj'][i] = BAR['obj']:CreateTexture(nil, 'OVERLAY')
		BAR['tick']['obj'][i]:SetTexture('Interface\\AddOns\\SliceCommander\\Images\\solid.tga')
		BAR['tick']['obj'][i]:SetWidth(1*SC.V.pxW)
		BAR['tick']['obj'][i]:SetVertexColor(226/255, 226/255, 226/255, 0.75)
	end
end

function SliceCommander:NewIcon(icon, name)
	local f = CreateFrame("Frame", nil, VTimerEnergy)
	f:SetFrameStrata("HIGH")
	f:SetFrameLevel(1)
	f:SetSize(20*SC.V.pxW, 20*SC.V.pxH)
	f:Hide()
	local fIcon = f:CreateTexture(nil, "OVERLAY")
	fIcon:SetAllPoints(f)
	fIcon:SetAlpha(1)
	fIcon:SetTexCoord(.08, .92, .08, .92)
	fIcon:SetTexture(icon)
	f.border = SliceCommander:tukSkin(f, fIcon)

	for i,v in pairs(f.border) do
		v:SetFrameStrata("MEDIUM")
		v:SetFrameLevel(i+1)
	end

	f.overlay = CreateFrame('Frame', nil, f)
	f.overlay:SetFrameStrata("HIGH")
	f.overlay:SetFrameLevel(2)
	f.overlay:SetAllPoints(f)
	f.overlay:SetBackdrop({
		bgFile="Interface\\AddOns\\SliceCommander\\Images\\solid.tga",
		edgeFile="",
		tile=true, tileSize=1, edgeSize=0,
		insets={left=0, right=0, top=0, bottom=0}
	})
	f.overlay:SetBackdropColor(0,0,0,.3)
	f.overlay:Hide()

	f.iconTxt = f.overlay:CreateFontString(nil, 'OVERLAY')
	f.iconTxt:SetJustifyH("CENTER")
	f.iconTxt:SetJustifyV("MIDDLE")
	f.iconTxt:SetSize(20*SC.V.pxW, 15*SC.V.pxH)
	f.iconTxt:SetPoint('CENTER', f, "CENTER", 2*SC.V.pxW, 0)
	f.iconTxt:SetFontObject(SC.FontIcon)
	f.iconTxt:SetShadowColor(0,0,0,1)
	f.iconTxt:SetShadowOffset(2*SC.V.pxW, -2*SC.V.pxH)

	return f
end

function SliceCommander:NewFont(name, FontSize, aShadow, rColor, gColor, bColor)
	local f = CreateFont(name)
	if not f:SetFont(self.fontPath, FontSize) then
		self.fontPath = STANDARD_TEXT_FONT
		f:SetFont(self.fontPath, FontSize)
	end
	f:SetShadowColor(0, 0, 0, aShadow)
	f:SetTextColor(rColor, gColor, bColor, 1)
	f:SetShadowOffset(0.8, -0.8)

	return f
end

function SliceCommander:ApplySkin(isApply)
	if not self.ready then return end
	self:SetWidth(SC.SET.Width)
	self:ShowHideBorder(isApply)
end

function SliceCommander:CreateTextureSkin(frame, w, h, color, level, texture)
	local t = CreateFrame('Frame', nil, frame)
	t:SetBackdrop({
		bgFile="Interface\\AddOns\\SliceCommander\\Images\\solid.tga",
		edgeFile="",
		tile=true, tileSize=1, edgeSize=0,
		insets={left=0, right=0, top=0, bottom=0}
	})
	t:SetFrameLevel(level)
	t:SetFrameStrata("LOW")
	t:SetBackdropColor(unpack(color))
	if texture then
		t:SetPoint("CENTER", texture, "CENTER", 0, 0)
		t:SetSize(texture:GetWidth()+w, texture:GetHeight()+h)
	else
		t:SetPoint("CENTER", frame, "CENTER", 0, 0)
		t:SetSize(frame:GetWidth()+w, frame:GetHeight()+h)
	end
	t:Show()

	return t
end

function SliceCommander:tukSkin(frame, texture)
	return {
		[1] = SliceCommander:CreateTextureSkin(frame, 6*SC.V.pxW, 6*SC.V.pxH, SC.V.bColor, 1, texture),
		[2] = SliceCommander:CreateTextureSkin(frame, 4*SC.V.pxW, 4*SC.V.pxH, SC.V.wColor, 2, texture),
		[3] = SliceCommander:CreateTextureSkin(frame, 2*SC.V.pxW, 2*SC.V.pxH, SC.V.bColor, 3, texture)
	}
end

local buffs, debuffs = {}, {}
local function scanAuras(unit, filter, cache)
	wipe(cache)
	if not UnitExists(unit) then return end
	for i = 1, 40 do
		local name, _, icon, count, _, duration, expires, caster, _, _, id = UnitAura(unit, i, filter)
		if not name then break end
		if not caster or caster == "player" or UnitIsUnit(caster, "player") then
			local aura = {icon = icon, count = count or 0, duration = duration or 0, expires = expires or 0}
			cache[name] = aura
			if id then cache[id] = aura end
		end
	end
end

function SliceCommander:UNIT_AURA(event, unit)
	if unit == "player" then self.playerDirty = true end
	if unit == "target" then self.targetDirty = true end
end

function SliceCommander:EnableBar(bar, duration, text, expire)
	local frame = bar.obj
	bar.expire = expire
	local maximum = SC.SET.FullTimer and duration or 6
	if bar.maximum ~= maximum then
		bar.maximum = maximum
		frame:SetMinMaxValues(0, maximum)
	end
	local label = SC.SET.SpellText and text or ""
	if bar.label ~= label then
		bar.label = label
		frame.text2:SetText(label)
	end
	if not frame:IsShown() then
		frame:Show()
		self.layoutDirty = true
	end
	local left = expire - SC.tNow
	frame:SetValue(left)
	frame.text:SetFormattedText("%.1f", left)
end

function SliceCommander:HideBar(bar)
	bar.expire = 0
	if not bar.obj:IsShown() then return end
	bar.obj.text:SetText("")
	bar.obj:Hide()
	self.layoutDirty = true
end

function SliceCommander:AbilityCDBar(bar, display)
	if not display or not bar.name then
		bar.cdEnd, bar.checked = nil, nil
		self:HideBar(bar)
		return
	end
	if self.cooldownDirty or not bar.checked then
		local start, duration, enabled = GetSpellCooldown(bar.name)
		bar.checked = true
		if start and duration and start > 0 and duration > 2 and (enabled == 1 or enabled == true) then
			bar.cdEnd, bar.cdLength = start + duration, duration
		else
			bar.cdEnd = nil
		end
	end
	if bar.cdEnd and bar.cdEnd > SC.tNow then
		self:EnableBar(bar, bar.cdLength, bar.name .. " (CD)", bar.cdEnd)
	else
		self:HideBar(bar)
	end
end

local function updateTicks(bar, remaining)
	local step = bar.tick.value
	local nextTick = remaining % step
	if nextTick == 0 then nextTick = step end
	for _, marker in ipairs(bar.tick.obj) do
		if nextTick <= remaining and nextTick <= bar.maximum then
			marker:ClearAllPoints()
			marker:SetPoint("LEFT", bar.obj, "LEFT", bar.obj:GetWidth() * nextTick / bar.maximum, 0)
			marker:Show()
		else
			marker:Hide()
		end
		nextTick = nextTick + step
	end
end

function SliceCommander:UpdateBar(key, alerts)
	local bar = SC.BARS[key]
	local previous = bar.observed or 0
	local aura = (bar.type == 1 and buffs or debuffs)[bar.name]
	if key == "DP" then aura = aura or debuffs[2818] end
	if key == "EA" then aura = aura or debuffs[SC_SPELL_SA] end
	local prefix = key == "RUP" and "RUP_" or ""
	bar.observed = aura and aura.expires > SC.tNow and aura.expires or nil
	if not SC.SET.display[key] or not bar.observed then
		if alerts and SC.SET.display[key] and bar.obj:IsShown() then
			self:Sound(prefix .. (UnitAffectingCombat("player") and "Fail" or "Expire"))
		end
		self:HideBar(bar)
		bar.pending = 3
		return
	end
	local left = aura.expires - SC.tNow
	if aura.expires > previous + 0.01 then
		bar.pending = 3
		if alerts and not (self.newTarget and bar.type == 2 and aura.duration - left > .5) then
			if previous <= SC.tNow then
				self:Sound(prefix .. "Applied")
			else
				local stage = math.max(1, math.min(3, math.ceil(previous - GetTime())))
				self:Sound((key == "RUP" and "RUP_Refresh" or "Apply") .. stage)
			end
		elseif key == "AR" and SC.SET.ARMarioMod then
			self:Sound(aura.duration > 16 and "ARSound_Glyphed" or "ARSound")
		end
	end
	if bar.icon ~= aura.icon then
		bar.icon = aura.icon
		bar.obj.icon:SetTexture(aura.icon)
	end
	self:EnableBar(bar, math.max(left, aura.duration), bar.name or "", aura.expires)
	if bar.tick then updateTicks(bar, left) end
	if alerts and left <= 3 then
		local stage = math.ceil(left)
		if stage <= (bar.pending or 3) then
			self:Sound(alerts[stage])
			bar.pending = stage - 1
		end
	end
end

function SliceCommander:CPColor(name, count, isMine)
	local nameUID = UnitGUID("target")
	local cpColor, borderColor
	if not nameUID then
		nameUID = UnitGUID("player")
	end
	for i = 1, 5 do
	  	if SC.BARS['CP']['target'] ~= nameUID then
			--noinspection ArrayElementZero
			cpColor = SC.V.CP[7]--Gray
		else
			if name and isMine == "player" and i <= count and SC.SET.colorCP then
				cpColor = SC.V.CP[6]--Green
			else
				cpColor = SC.V.CP[i]--Yellow
			end
		end
		if name and isMine == "player" and i <= count then
			borderColor = SC.V.CP[6]--Green
		else
			borderColor = SC.V.wColor--White
		end
		SC.BARS['CP']['obj'].combos[i].bg:SetVertexColor(unpack(cpColor))
	  	SC.BARS['CP']['obj'].combos[i].border[2]:SetBackdropColor(unpack(borderColor))
	end
end

local function poisonTime(aura)
	if aura then return math.max(0, aura.expires - GetTime()) * 1000 end
	return 0
end

local function updatePoison(bar, remaining)
	bar:SetValue(remaining)
	if remaining > 0 then bar:Show() else bar:Hide() end
end

local function enchantTimes(...)
	local main, mainTime = ...
	local off, offTime = select(select("#", ...) >= 8 and 5 or 4, ...)
	return main and tonumber(mainTime) or 0, off and tonumber(offTime) or 0
end

function SliceCommander:PoisonBar()
	local mh, oh = 0, 0
	if SC.SET.display.Poison then
		mh, oh = enchantTimes(GetWeaponEnchantInfo())
		if mh <= 0 then mh = poisonTime(buffs[2823] or buffs[13218] or buffs[8679]) end
		if oh <= 0 then oh = poisonTime(buffs[3408] or buffs[5761]) end
	end
	updatePoison(SC.OTHER.MH.obj, mh)
	updatePoison(SC.OTHER.OH.obj, oh)
	self.hasPoison = mh > 0 or oh > 0
end

local function tricksMacro(target)
	return "/cast [mod:alt,@" .. target .. ",help,nodead][help,nodead][@targettarget,help,nodead] " .. SC_SPELL_TOT
end

function SliceCommander:CreateToTMacro(target)
	if not self.ready or InCombatLockdown() or not SC_SPELL_TOT then return end
	target = strtrim(target or "")
	if #target > 80 or not target:match("^[%a\128-\255][%w\128-\255%-]*$") then return end
	local index = GetMacroIndexByName("SliceCommander_ToT")
	if not index or index == 0 then index = GetMacroIndexByName("SC_ToT") end
	local body = tricksMacro(target)
	if index and index > 0 then
		local previous = SC.SET.ToTTarget or ""
		local legacy = "/cast [@" .. previous .. ",modifier:alt] [help] [@targettarget, help][@none,@=" .. previous .. "] " .. SC_SPELL_TOT
		local current = GetMacroBody(index)
		if current ~= tricksMacro(previous) and current ~= legacy then return end
		index = EditMacro(index, nil, nil, body) or index
	else
		local _, used = GetNumMacros()
		if used >= (MAX_CHARACTER_MACROS or 30) then return end
		index = CreateMacro("SC_ToT", "INV_MISC_QUESTIONMARK", body, true)
	end
	if index and GetMacroBody(index) == body then
		SC.SET.ToTTarget = target
		print(L["Macro update"])
		return true
	end
end

function SliceCommander:ActiveTalentGroup()
	local group = C_Talent and C_Talent.GetActiveTalentGroup and C_Talent.GetActiveTalentGroup()
	if (not group or group < 1) and GetActiveTalentGroup then group = GetActiveTalentGroup(false, false) end
	return group and group > 0 and group or 1
end

function SliceCommander:UNIT_HEALTH(event, unit)
	if not self.ready then return end
	if not unit or unit == "player" then self:PlayerHealth() end
	if unit and unit ~= "target" then return end
	local icon = SC.OTHER.HEALTH.obj
	local group = self:ActiveTalentGroup()
	local health, maximum = UnitHealth("target") or 0, UnitHealthMax("target") or 0
	if SC.SET["checkHealthSpec" .. group] ~= false and health > 0 and maximum > 0 and health <= maximum * .35
		and UnitCanAttack("player", "target") then
		if not icon:IsShown() then
			self:Sound("HealthUnder")
			icon:Show()
		end
	else
		icon:Hide()
	end
end

function SliceCommander:RefreshHealth()
	if self.moving then self:MoveStop() end
	self:UNIT_HEALTH()
	self:Energy()
	self:RefreshThreat()
end

function SliceCommander:PlayerHealth()
	if not self.ready then return end
	local bar = SC.BARS.HEALTH
	local health, maximum = UnitHealth("player") or 0, UnitHealthMax("player") or 0
	if not SC.SET.display.HEALTH or maximum <= 0 or (SC.SET.healthHideCombat and not UnitAffectingCombat("player")) then
		self:HideBar(bar)
		return
	end
	local percent = math.min(100, health * 100 / maximum)
	if bar.expire > 35 and percent <= 35 then
		self:Sound("LowHealthUnder")
	elseif bar.expire > 50 and percent <= 50 then
		self:Sound("MidHealthUnder")
	end
	if not bar.obj:IsShown() then
		bar.obj:Show()
		self.layoutDirty = true
	end
	bar.expire = percent
	local green = percent * 2.55
	bar.obj:SetValue(percent)
	bar.obj.text:SetText(SC.SET.healthValue and health or string.format("%.1f", percent))
	bar.obj:SetStatusBarColor(math.min(210, math.max(50, 255 - green)) / 255, math.min(210, math.max(50, green)) / 255, 50/255)
end

function SliceCommander:RefreshThreat()
	self.threatDirty = true
end

function SliceCommander:TargetThreat()
	local bar = SC.BARS.THREAT
	if not SC.SET.display.THREAT or (SC.SET.ThreatGroupOnly and not IsInGroup()) or not UnitExists("target") then
		self:HideBar(bar)
		return
	end
	local tanking, _, _, raw = UnitDetailedThreatSituation("player", "target")
	if not raw or raw <= 0 then
		self:HideBar(bar)
		return
	end
	local red = raw * 255 / 110
	if tanking == 1 or tanking == true then raw, red = 100, 255 end
	bar.expire = raw
	bar.obj:SetValue(raw)
	bar.obj.text:SetFormattedText("%.1f", raw)
	bar.obj:SetStatusBarColor(math.min(210, math.max(50, red - 45)) / 255, math.min(210, math.max(50, 305 - red)) / 255, 50/255)
	if not bar.obj:IsShown() then
		bar.obj:Show()
		self.layoutDirty = true
	end
end

function SliceCommander:SetPoisonTransparency(value)
	if not self.ready then return end
	local opacity = value / 100
	VTimerEnergy:SetAlpha(opacity)
	SC.OTHER.MH.obj:SetAlpha(opacity)
	SC.OTHER.OH.obj:SetAlpha(opacity)
	SC.OTHER.AS.obj:SetAlpha(opacity)
end

function SliceCommander:RefreshPoisons()
	self.poisonDirty = true
end

function SliceCommander:TestBF()
	local icon = SC.OTHER.BF.obj
	if SC.SET.display.BF and buffs[SC_SPELL_BF] then icon:Show() else icon:Hide() end
end

function SliceCommander:TestDPCP()
	local poison = debuffs[SC_SPELL_DP] or debuffs[2818]
	local count = poison and poison.expires > SC.tNow and poison.count or 0
	if self.poisonCount ~= count or self.colorCP ~= SC.SET.colorCP or self.comboTarget ~= SC.BARS.CP.target then
		self.poisonCount, self.colorCP, self.comboTarget = count, SC.SET.colorCP, SC.BARS.CP.target
		self:CPColor(poison, count, "player")
	end
end

function SliceCommander:Latency(now)
	if not self.nextLatency or self.nextLatency <= now then
		local _, _, home, world = GetNetStats()
		SC.lag = math.max(0, world or home or 0)
		self.nextLatency = now + 1
	end
	SC.tNow = now + (SC.SET.PadLatency and math.min(1, SC.lag * .002) or 0)
end

function SliceCommander:MaxEnergy()
	local maximum = UnitPowerMax("player", SPELL_POWER_ENERGY)
	return maximum and maximum > 0 and maximum or 100
end

function SliceCommander:Energy()
	local value, maximum = UnitPower("player", SPELL_POWER_ENERGY) or 0, self:MaxEnergy()
	if self.energyMax ~= maximum then
		self.energyMax = maximum
		VTimerEnergy:SetMinMaxValues(0, maximum)
		self:Config_OtherVars()
	end
	VTimerEnergy:SetValue(value)
	VTimerEnergyTxt:SetText(value)
	local level, warning = 0
	if SC.LastEnergy and value > SC.LastEnergy then
		for i = 1, 3 do
			local threshold = SC.SET["Energy" .. i]
			if threshold > level and SC.LastEnergy < threshold and value >= threshold then
				level, warning = threshold, "EnergySound" .. i
			end
		end
	end
	if warning then self:Sound(warning) end
	SC.LastEnergy = value
	if not SC.SET.IsLocked then
		self:SetPoisonTransparency(100)
	elseif value >= maximum and not UnitAffectingCombat("player") and not (SC.SET.PoisonTransparencyShow and self.hasPoison) then
		self:SetPoisonTransparency(SC.SET.EnergyTrans)
	else
		self:SetPoisonTransparency(SC.SET.FrameOpacity)
	end
end

function SliceCommander:GCD()
	local bar = SC.OTHER.AS
	local remaining = (bar.expire or 0) - GetTime()
	if not SC.SET.displayGCD or remaining <= 0 then
		bar.expire = nil
		bar.obj:Hide()
	else
		bar.obj:SetValue(remaining)
	end
end

local effectKeys = {"GAR", "EA", "FE", "KS", "CS", "DP", "ENV", "AR", "SD"}
local cooldownKeys = {"ToT", "ARCD", "FECD", "SDCD", "VAN", "CB"}

function SliceCommander:Refresh()
	self.silent = true
	self:UpdateHealthOptions()
	self.nextPoll, self.nextAura, self.nextLatency = 0, 0, 0
	self:RefreshHealth()
	self:SetComboPts()
	self:CheckGCD()
	self.layoutDirty = true
	self:OnUpdate(.1)
	self.silent = nil
end

function SliceCommander:OnUpdate(elapsed)
	if not self.ready then return end
	self.elapsed = (self.elapsed or 0) + elapsed
	if self.elapsed < .05 then return end
	self.elapsed = 0
	local now = GetTime()
	self:Latency(now)
	if now >= self.nextPoll then
		self.nextPoll = now + .25
		self.threatDirty, self.poisonDirty, self.cooldownDirty = true, true, true
		self:SetComboPts()
	end
	if now >= self.nextAura then
		self.nextAura = now + 1
		self.playerDirty, self.targetDirty = true, true
	end
	if self.playerDirty then
		scanAuras("player", "HELPFUL|PLAYER", buffs)
		self.playerDirty, self.poisonDirty = false, true
	end
	if self.targetDirty then
		scanAuras("target", "HARMFUL|PLAYER", debuffs)
		self.targetDirty = false
	end
	if self.poisonDirty then self:PoisonBar() self.poisonDirty = false end
	if self.threatDirty then self:TargetThreat() self.threatDirty = false end
	self:Energy()
	self:GCD()
	self:UpdateBar("RUP", SC.soundRup)
	self:UpdateBar("SnD", SC.soundSnd)
	for _, key in ipairs(effectKeys) do self:UpdateBar(key) end
	for _, key in ipairs(cooldownKeys) do
		self:AbilityCDBar(SC.BARS[key], SC.SET.display[key == "FECD" and "FE" or key])
	end
	self.cooldownDirty, self.newTarget = false, false
	self:TestDPCP()
	self:TestBF()
	if self.layoutDirty then self:ChangeAnchor() end
end

if not SlashCmdList.RELOADUI then
	SLASH_RELOADUI1 = "/rl"
	SlashCmdList.RELOADUI = ReloadUI
end

SLASH_SLICECOMMANDER1 = "/slicecommander"
SLASH_SLICECOMMANDER2 = "/sc"
SlashCmdList.SLICECOMMANDER = function(msg)
	local command, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	command = command:lower()
	if command == "lock" or command == "unlock" then
		SliceCommander:LockCkecked(command == "lock")
	elseif command == "eyefinity" then
		local value = tonumber(rest)
		if value and value > 0 and value < math.huge then
			SC.SET.eyefinity = value
			if SliceCommander.ready then SliceCommander:UpdateScale() end
		end
	elseif command == "tot" then
		if not SliceCommander:CreateToTMacro(rest) then print(L["Macro not updated"]) end
	elseif not InCombatLockdown() then
		InterfaceOptionsFrame_OpenToCategory(SliceCommander.optionsFrame or "SliceCommander")
	end
end