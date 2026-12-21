local utils = require "mp.utils"
local opts = { name = "SENSOR", url = "", replay = "", panel = false, curl = "curl", logo = "" }
require("mp.options").read_options(opts, "hud")

local color = "\\1c&HA0FFA0&\\3c&H000000&\\shad0"
local atan2 = math.atan2 or math.atan
local floor = math.floor

local overlay = mp.create_osd_overlay("ass-events")

local started = os.time()
local counters = {}
local weather
local weather_time
local panel_error

local live = false
local retry_at = 0
local deadline
local position

local function read(path)
  local f = io.open(path)

  if not f then
    return ""
  end

  local content = f:read("*a")
  f:close()
  return content
end

local function cpu_temp_path()
  for zone = 0, 9 do
    local dir = "/sys/class/thermal/thermal_zone" .. zone

    if read(dir .. "/type"):find("x86_pkg_temp") then
      return dir .. "/temp"
    end
  end
end

local cpu_temp = cpu_temp_path()
local hostname = read("/proc/sys/kernel/hostname"):gsub("%s", ""):upper()

local function mbps(iface, direction)
  local bytes = tonumber(read("/sys/class/net/" .. iface .. "/statistics/" .. direction .. "_bytes"))
  local now = mp.get_time()
  local last = counters[iface .. direction]
  counters[iface .. direction] = { bytes = bytes, time = now }

  if not last then
    return 0
  end

  return (bytes - last.bytes) * 8 / 1e6 / (now - last.time)
end

local function sun(lat, lon, time)
  local days = time / 86400 - 10957.5
  local anomaly = math.rad((357.529 + 0.98560028 * days) % 360)
  local longitude = math.rad((280.459 + 0.98564736 * days) % 360 + 1.915 * math.sin(anomaly) + 0.020 * math.sin(2 * anomaly))
  local tilt = math.rad(23.439 - 0.00000036 * days)
  local ascension = atan2(math.cos(tilt) * math.sin(longitude), math.cos(longitude))
  local declination = math.asin(math.sin(tilt) * math.sin(longitude))
  local sidereal = (18.697374558 + 24.06570982441908 * days) % 24
  local hour = math.rad(sidereal * 15 + lon) - ascension
  local phi = math.rad(lat)
  local elevation = math.asin(math.sin(phi) * math.sin(declination) + math.cos(phi) * math.cos(declination) * math.cos(hour))
  local azimuth = atan2(-math.sin(hour), math.tan(declination) * math.cos(phi) - math.sin(phi) * math.cos(hour))
  return math.deg(azimuth) % 360, math.deg(elevation)
end

local function clock(seconds)
  seconds = floor(seconds)
  return string.format("%02d:%02d:%02d", floor(seconds / 3600), floor(seconds / 60) % 60, seconds % 60)
end

local function dms(value, positive, negative)
  local degrees = floor(math.abs(value))
  local minutes = (math.abs(value) - degrees) * 60
  return string.format("%02d°%05.2f'%s", degrees, minutes, value >= 0 and positive or negative)
end

local function signal()
  local w, h = mp.get_property_number("width"), mp.get_property_number("height")
  local codec, fps = mp.get_property("video-format"), mp.get_property_number("container-fps")

  if not (live and w and h and codec and fps) then
    return "NO SIGNAL"
  end

  return string.format("%dx%d %s %d FPS", w, h, codec:upper(), fps)
end

local function text(align, x, y, size, lines)
  return string.format("{\\an%d\\pos(%d,%d)\\fnB612 Mono\\fs%d\\bord1.5%s}%s", align, x, y, size, color, table.concat(lines, "\\N"))
end

local function rect(x, y, w, h)
  return string.format("m %d %d l %d %d %d %d %d %d ", x, y, x + w, y, x + w, y + h, x, y + h)
end

local ruler = ""

for tick = -15, 15 do
  ruler = ruler .. rect(960 + tick * 20, 84, 2, tick % 5 == 0 and 14 or 7)
end

local function source()
  if opts.replay == "" then
    return opts.url
  end

  local start = os.time() - 86400
  return string.format("%s/start/%d/end/%d/index.m3u8", opts.replay, start, start + 3600)
end

local function connect(now)
  retry_at = now + 5
  deadline = now + 10 -- opening a stream can take 4 seconds
  mp.commandv("loadfile", source())
end

local function watch(now)
  if mp.get_property_bool("idle-active") and now >= retry_at then
    connect(now)
  end

  local pos = mp.get_property_number("time-pos")

  if live and pos ~= position then
    position = pos
    deadline = now + 5
  end

  if deadline and now >= deadline then
    mp.commandv("stop")
  end
end

local function pace()
  if opts.replay ~= "" then
    return
  end

  local buffered = mp.get_property_number("demuxer-cache-duration", 1)
  local speed = 1 + 0.1 * (buffered - 1) -- the cameras pause for 700 ms at keyframes

  mp.set_property_number("speed", math.max(0.9, math.min(speed, 1.25)))
end

local function fetch_weather()
  mp.command_native_async({
    name = "subprocess",
    args = { opts.curl, "-s", "-m", "20", "https://wttr.in/?format=j1" },
    capture_stdout = true,
    playback_only = false,
  }, function(ok, result)
    if not ok or result.status ~= 0 then
      return
    end

    local data = utils.parse_json(result.stdout)

    if not data then
      return
    end

    weather = data
    weather_time = os.time()
  end)
end

local function panel(label, now)
  local header = { hostname .. " // ISR NODE", label }
  local right = {}

  local width = mp.get_property_number("width")
  local crop = mp.get_property("video-crop"):match("^%d+")

  if live and width and crop then
    header[#header + 1] = string.format("ZOOM %.2fX DIG", width / crop)
  end

  if weather then
    local current = weather.current_condition[1]
    local area = weather.nearest_area[1]
    local astronomy = weather.weather[1].astronomy[1]
    local lat, lon = tonumber(area.latitude), tonumber(area.longitude)
    local azimuth, elevation = sun(lat, lon, now)

    header[#header + 1] = "MODE " .. (elevation > 0 and "DAY TV" or elevation > -6 and "TWILIGHT" or "LOW LIGHT")
    right = {
      "ENV  " .. area.areaName[1].value:upper(),
      string.format("OAT %s°F / %s°C", current.temp_F, current.temp_C),
      string.format("RH %s%%  CLD %s%%", current.humidity, current.cloudcover),
      string.format("WIND %03d° %s MPH", tonumber(current.winddirDegree), current.windspeedMiles),
      string.format("QNH %s HPA  VIS %s MI", current.pressure, current.visibilityMiles),
      string.format("SUN AZ %03.0f° EL %+03.0f°", azimuth, elevation),
      string.format("SR %s  SS %s", astronomy.sunrise, astronomy.sunset),
      string.format("MOON %s%%", astronomy.moon_illumination),
      dms(lat, "N", "S") .. " " .. dms(lon, "E", "W"),
      "WX AGE " .. clock(now - weather_time),
      "",
    }
  end

  local memory = read("/proc/meminfo")
  local total = memory:match("MemTotal:%s+(%d+)") / 1048576
  local available = memory:match("MemAvailable:%s+(%d+)") / 1048576
  local uptime = tonumber(read("/proc/uptime"):match("^(%S+)"))
  local system = {
    "SYS",
    string.format("CPU %.0f°C  LOAD %s", read(cpu_temp) / 1000, read("/proc/loadavg"):match("^(%S+)")),
    string.format("MEM %.1f / %.1f GB", total - available, total),
    string.format("UP %dD %s", floor(uptime / 86400), clock(uptime % 86400)),
    string.format("UPLINK %s DBM", read("/proc/net/wireless"):match("wlo1:%s+%S+%s+%S+%s+(-?%d+)")),
    string.format("WAN RX %.2f TX %.2f MBPS", mbps("wlo1", "rx"), mbps("wlo1", "tx")),
    string.format("LAN RX %.2f MBPS", mbps("lan0", "rx")),
  }

  for _, line in ipairs(system) do
    right[#right + 1] = line
  end

  return table.concat({
    text(7, 24, 20, 20, header),
    text(8, 960, 14, 26, { os.date("!%Y-%m-%d %H:%M:%SZ", now) }),
    text(8, 960, 50, 18, { os.date("%H:%M:%S %Z", now) }),
    text(9, 1896, 130, 20, right),
    text(2, 960, 1064, 20, {
      string.format("DROP %d  PTS %.1f", mp.get_property_number("frame-drop-count", 0), mp.get_property_number("time-pos", 0)),
      (live and (opts.replay == "" and "LIVE" or "REPLAY -24H") or "DOWN") .. "  T+ " .. clock(now - started),
    }),
  }, "\n")
end

local function header(label)
  local plain = text(7, 24, 20, 20, { label })

  if not opts.panel then
    return plain
  end

  local ok, result = pcall(panel, label, os.time())

  if ok then
    panel_error = nil
    return result
  end

  if result ~= panel_error then
    panel_error = result
    mp.msg.error(result)
  end

  return plain
end

local function draw()
  local w, h = mp.get_osd_size()
  local shapes = opts.panel and ruler or rect(0, 0, w, 2) .. rect(0, h - 2, w, 2) .. rect(0, 0, 2, h) .. rect(w - 2, 0, 2, h)
  local events = {}

  if not live then
    events = { text(5, w / 2, h * 0.46, 72 * h / 1080, { "NO SIGNAL" }) }
  end

  events[#events + 1] = header(opts.name .. "  EO  " .. signal())
  events[#events + 1] = "{\\an7\\pos(0,0)\\bord1" .. color .. "\\p1}" .. shapes .. "{\\p0}"

  overlay.res_x = w
  overlay.res_y = h
  overlay.data = table.concat(events, "\n")
  overlay:update()
end

mp.register_event("playback-restart", function()
  live = true
end)

mp.register_event("end-file", function()
  live = false
  deadline = nil
end)

if opts.panel then
  mp.command_native({
    name = "overlay-add",
    id = 0,
    x = 1616,
    y = 40,
    file = opts.logo, -- lol
    offset = 0,
    fmt = "bgra",
    w = 264,
    h = 64,
    stride = 264 * 4,
  })

  fetch_weather()
  mp.add_periodic_timer(900, fetch_weather)
end

mp.add_periodic_timer(1, function()
  watch(mp.get_time())
  pace()
  draw()
end)
