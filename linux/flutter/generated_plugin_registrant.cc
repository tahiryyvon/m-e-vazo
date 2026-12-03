//
//  Generated file. Do not edit.
//

// clang-format off

#include "generated_plugin_registrant.h"

#include <audio_decoder/audio_decoder_plugin.h>
#include <audioplayers_linux/audioplayers_linux_plugin.h>
#include <fullscreen_window/fullscreen_window_plugin.h>
#include <record_linux/record_linux_plugin.h>
#include <url_launcher_linux/url_launcher_plugin.h>
#include <volume_controller/volume_controller_plugin.h>
#include <webview_win_floating/webview_win_floating_plugin.h>

void fl_register_plugins(FlPluginRegistry* registry) {
  g_autoptr(FlPluginRegistrar) audio_decoder_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "AudioDecoderPlugin");
  audio_decoder_plugin_register_with_registrar(audio_decoder_registrar);
  g_autoptr(FlPluginRegistrar) audioplayers_linux_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "AudioplayersLinuxPlugin");
  audioplayers_linux_plugin_register_with_registrar(audioplayers_linux_registrar);
  g_autoptr(FlPluginRegistrar) fullscreen_window_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "FullscreenWindowPlugin");
  fullscreen_window_plugin_register_with_registrar(fullscreen_window_registrar);
  g_autoptr(FlPluginRegistrar) record_linux_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "RecordLinuxPlugin");
  record_linux_plugin_register_with_registrar(record_linux_registrar);
  g_autoptr(FlPluginRegistrar) url_launcher_linux_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "UrlLauncherPlugin");
  url_launcher_plugin_register_with_registrar(url_launcher_linux_registrar);
  g_autoptr(FlPluginRegistrar) volume_controller_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "VolumeControllerPlugin");
  volume_controller_plugin_register_with_registrar(volume_controller_registrar);
  g_autoptr(FlPluginRegistrar) webview_win_floating_registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "WebviewWinFloatingPlugin");
  webview_win_floating_plugin_register_with_registrar(webview_win_floating_registrar);
}
