-- One of the two Danas of irda_two_danas.py: DRIVE_LUA drives it, this joins it to the other.
local m=manager.machine
local cpu=m.devices[":maincpu"]
local bus=cpu.spaces.program
local me,dir=os.getenv("IR_ME"),os.getenv("IR_SYNC")
local baud=m.ioport.ports[":serial1:BAUD"]:field(0x3ffff)
local lines=m.ioport.ports[":serial1:LINES"]:field(2)
local speeds={[0x326]=9600,[0x226]=19200,[0x126]=38400,[0x238]=57600,[0x138]=115200}
local log=assert(io.open(dir.."/"..me.."/link.txt","w"))
local mine,other
if me=="a" then mine=assert(io.open(dir.."/ab","w")); other=assert(io.open(dir.."/ba","r"))
else other=assert(io.open(dir.."/ab","r")); mine=assert(io.open(dir.."/ba","w")) end
local frame,last,mounted=0,0,false
emu.register_frame_done(function()
 frame=frame+1
 if other then
  mine:write(".");mine:flush()
  if not other:read(1) then other:close();other=nil;log:write("F="..frame.." alone\n");log:flush() end
 end
 if not mounted then
  mounted=true
  m.images[":serial1:stream"]:load("socket.127.0.0.1:"..os.getenv("IR_PORT"))
  lines.user_value=0                             -- light has no RTS
 end
 local pc=cpu.state.CURPC.value
 if pc>=0x10000000 and pc<0x10010000 then return end
 local u=bus:read_u16(0xfffff912)&0x3fff
 if u~=last then
  last=u;log:write(string.format("F=%d UBAUD2=%04X\n",frame,u));log:flush()
  if speeds[u] then baud.user_value=speeds[u] end
 end
end)
dofile(os.getenv("DRIVE_LUA"))
