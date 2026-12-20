-- Make a Bluetooth audio output the default the moment it shows up.
-- On its own, WirePlumber only goes back to an output you picked before,
-- so new earbuds (or ones connected after you chose the speaker) stay silent.
-- Only the output switches: Bluetooth mics drop playback to call quality.

local log = Log.open_topic ("s-custom-bt-autoswitch")

SimpleEventHook {
  name = "custom/bt-autoswitch",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-added" },
      Constraint { "media.class", "=", "Audio/Sink" },
      Constraint { "device.api", "=", "bluez5" },
    },
  },
  execute = function (event)
    local node = event:get_subject ()
    local name = node.properties ["node.name"]
    local om = event:get_source ():call ("get-object-manager", "metadata")
    local metadata = om:lookup { Constraint { "metadata.name", "=", "default" } }
    if not name or not metadata then
      return
    end
    log:info ("Bluetooth output appeared, making it the default: " .. name)
    metadata:set (0, "default.configured.audio.sink", "Spa:String:JSON",
        Json.Object { name = name }:to_string ())
  end
}:register ()
