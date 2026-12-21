// SPDX-License-Identifier: GPL-2.0-only
// Stub implementation of the Ghostty embedder API for Sadoyo's vendored OmniWM
// feature. The real GhosttyKit.xcframework is built from Zig sources upstream;
// Sadoyo ships this no-op stub so OmniWM's Quake-terminal code compiles and
// links, and ghostty_init failing makes the Ghostty provider report itself
// unavailable at runtime. Generated from the pinned ghostty.h.

#define GHOSTTY_STATIC
#include "ghostty.h"

int ghostty_init(uintptr_t argc, char** argv) { (void)argc; (void)argv; return -1; }

void ghostty_cli_try_action(void) {
  (void)0;
}

ghostty_info_s ghostty_info(void) {
  return (ghostty_info_s){0};
}

const char* ghostty_translate(const char* p0) {
  return NULL;
}

void ghostty_string_free(ghostty_string_s p0) {
  (void)0;
}

ghostty_config_t ghostty_config_new() {
  return NULL;
}

void ghostty_config_free(ghostty_config_t p0) {
  (void)0;
}

ghostty_config_t ghostty_config_clone(ghostty_config_t p0) {
  return NULL;
}

void ghostty_config_load_cli_args(ghostty_config_t p0) {
  (void)0;
}

void ghostty_config_load_file(ghostty_config_t p0, const char* p1) {
  (void)0;
}

void ghostty_config_load_default_files(ghostty_config_t p0) {
  (void)0;
}

void ghostty_config_load_recursive_files(ghostty_config_t p0) {
  (void)0;
}

void ghostty_config_finalize(ghostty_config_t p0) {
  (void)0;
}

bool ghostty_config_get(ghostty_config_t p0, void* p1, const char* p2, uintptr_t p3) {
  return false;
}

ghostty_input_trigger_s ghostty_config_trigger(ghostty_config_t p0, const char* p1, uintptr_t p2) {
  return (ghostty_input_trigger_s){0};
}

bool ghostty_config_key_is_binding(ghostty_config_t p0, ghostty_input_key_s p1) {
  return false;
}

uint32_t ghostty_config_diagnostics_count(ghostty_config_t p0) {
  return 0;
}

ghostty_diagnostic_s ghostty_config_get_diagnostic(ghostty_config_t p0, uint32_t p1) {
  return (ghostty_diagnostic_s){0};
}

ghostty_string_s ghostty_config_open_path(void) {
  return (ghostty_string_s){0};
}

ghostty_app_t ghostty_app_new(const ghostty_runtime_config_s* p0, ghostty_config_t p1) {
  return NULL;
}

void ghostty_app_free(ghostty_app_t p0) {
  (void)0;
}

void ghostty_app_tick(ghostty_app_t p0) {
  (void)0;
}

void* ghostty_app_userdata(ghostty_app_t p0) {
  return NULL;
}

void ghostty_app_set_focus(ghostty_app_t p0, bool p1) {
  (void)0;
}

bool ghostty_app_key(ghostty_app_t p0, ghostty_input_key_s p1) {
  return false;
}

void ghostty_app_keyboard_changed(ghostty_app_t p0) {
  (void)0;
}

void ghostty_app_open_config(ghostty_app_t p0) {
  (void)0;
}

void ghostty_app_update_config(ghostty_app_t p0, ghostty_config_t p1) {
  (void)0;
}

bool ghostty_app_needs_confirm_quit(ghostty_app_t p0) {
  return false;
}

bool ghostty_app_has_global_keybinds(ghostty_app_t p0) {
  return false;
}

void ghostty_app_set_color_scheme(ghostty_app_t p0, ghostty_color_scheme_e p1) {
  (void)0;
}

ghostty_surface_config_s ghostty_surface_config_new() {
  return (ghostty_surface_config_s){0};
}

ghostty_surface_t ghostty_surface_new(ghostty_app_t p0, const ghostty_surface_config_s* p1) {
  return NULL;
}

void ghostty_surface_free(ghostty_surface_t p0) {
  (void)0;
}

void* ghostty_surface_userdata(ghostty_surface_t p0) {
  return NULL;
}

ghostty_app_t ghostty_surface_app(ghostty_surface_t p0) {
  return NULL;
}

ghostty_surface_config_s ghostty_surface_inherited_config(ghostty_surface_t p0, ghostty_surface_context_e p1) {
  return (ghostty_surface_config_s){0};
}

void ghostty_surface_update_config(ghostty_surface_t p0, ghostty_config_t p1) {
  (void)0;
}

bool ghostty_surface_needs_confirm_quit(ghostty_surface_t p0) {
  return false;
}

bool ghostty_surface_process_exited(ghostty_surface_t p0) {
  return false;
}

void ghostty_surface_refresh(ghostty_surface_t p0) {
  (void)0;
}

void ghostty_surface_draw(ghostty_surface_t p0) {
  (void)0;
}

void ghostty_surface_set_content_scale(ghostty_surface_t p0, double p1, double p2) {
  (void)0;
}

void ghostty_surface_set_focus(ghostty_surface_t p0, bool p1) {
  (void)0;
}

void ghostty_surface_set_occlusion(ghostty_surface_t p0, bool p1) {
  (void)0;
}

void ghostty_surface_set_size(ghostty_surface_t p0, uint32_t p1, uint32_t p2) {
  (void)0;
}

ghostty_surface_size_s ghostty_surface_size(ghostty_surface_t p0) {
  return (ghostty_surface_size_s){0};
}

uint64_t ghostty_surface_foreground_pid(ghostty_surface_t p0) {
  return 0;
}

ghostty_string_s ghostty_surface_tty_name(ghostty_surface_t p0) {
  return (ghostty_string_s){0};
}

void ghostty_surface_set_color_scheme(ghostty_surface_t p0, ghostty_color_scheme_e p1) {
  (void)0;
}

ghostty_input_mods_e ghostty_surface_key_translation_mods(ghostty_surface_t p0, ghostty_input_mods_e p1) {
  return (enum { GHOSTTY_MODS_NONE = 0, GHOSTTY_MODS_SHIFT = 1 << 0, GHOSTTY_MODS_CTRL = 1 << 1, GHOSTTY_MODS_ALT = 1 << 2, GHOSTTY_MODS_SUPER = 1 << 3, GHOSTTY_MODS_CAPS = 1 << 4, GHOSTTY_MODS_NUM = 1 << 5, GHOSTTY_MODS_SHIFT_RIGHT = 1 << 6, GHOSTTY_MODS_CTRL_RIGHT = 1 << 7, GHOSTTY_MODS_ALT_RIGHT = 1 << 8, GHOSTTY_MODS_SUPER_RIGHT = 1 << 9, })0;
}

bool ghostty_surface_key(ghostty_surface_t p0, ghostty_input_key_s p1) {
  return false;
}

bool ghostty_surface_key_is_binding(ghostty_surface_t p0, ghostty_input_key_s p1, ghostty_binding_flags_e* p2) {
  return false;
}

void ghostty_surface_text(ghostty_surface_t p0, const char* p1, uintptr_t p2) {
  (void)0;
}

void ghostty_surface_paste_text(ghostty_surface_t p0, const char* p1, uintptr_t p2) {
  (void)0;
}

void ghostty_surface_preedit(ghostty_surface_t p0, const char* p1, uintptr_t p2) {
  (void)0;
}

bool ghostty_surface_mouse_captured(ghostty_surface_t p0) {
  return false;
}

bool ghostty_surface_mouse_button(ghostty_surface_t p0, ghostty_input_mouse_state_e p1, ghostty_input_mouse_button_e p2, ghostty_input_mods_e p3) {
  return false;
}

void ghostty_surface_mouse_pos(ghostty_surface_t p0, double p1, double p2, ghostty_input_mods_e p3) {
  (void)0;
}

void ghostty_surface_mouse_scroll(ghostty_surface_t p0, double p1, double p2, ghostty_input_scroll_mods_t p3) {
  (void)0;
}

void ghostty_surface_mouse_pressure(ghostty_surface_t p0, uint32_t p1, double p2) {
  (void)0;
}

void ghostty_surface_ime_point(ghostty_surface_t p0, double* p1, double* p2, double* p3, double* p4) {
  (void)0;
}

void ghostty_surface_request_close(ghostty_surface_t p0) {
  (void)0;
}

void ghostty_surface_split(ghostty_surface_t p0, ghostty_action_split_direction_e p1) {
  (void)0;
}

void ghostty_surface_split_focus(ghostty_surface_t p0, ghostty_action_goto_split_e p1) {
  (void)0;
}

void ghostty_surface_split_resize(ghostty_surface_t p0, ghostty_action_resize_split_direction_e p1, uint16_t p2) {
  (void)0;
}

void ghostty_surface_split_equalize(ghostty_surface_t p0) {
  (void)0;
}

bool ghostty_surface_binding_action(ghostty_surface_t p0, const char* p1, uintptr_t p2) {
  return false;
}

void ghostty_surface_complete_clipboard_request(ghostty_surface_t p0, const ghostty_clipboard_complete_s* p1, void* p2) {
  (void)0;
}

void ghostty_surface_deny_clipboard_request(ghostty_surface_t p0, void* p1) {
  (void)0;
}

bool ghostty_surface_has_selection(ghostty_surface_t p0) {
  return false;
}

bool ghostty_surface_read_selection(ghostty_surface_t p0, ghostty_text_s* p1) {
  return false;
}

bool ghostty_surface_read_text(ghostty_surface_t p0, ghostty_selection_s p1, ghostty_text_s* p2) {
  return false;
}

void ghostty_surface_free_text(ghostty_surface_t p0, ghostty_text_s* p1) {
  (void)0;
}

void ghostty_surface_set_display_id(ghostty_surface_t p0, uint32_t p1) {
  (void)0;
}

void* ghostty_surface_quicklook_font(ghostty_surface_t p0) {
  return NULL;
}

bool ghostty_surface_quicklook_word(ghostty_surface_t p0, ghostty_text_s* p1) {
  return false;
}

ghostty_inspector_t ghostty_surface_inspector(ghostty_surface_t p0) {
  return NULL;
}

void ghostty_inspector_free(ghostty_surface_t p0) {
  (void)0;
}

void ghostty_inspector_set_focus(ghostty_inspector_t p0, bool p1) {
  (void)0;
}

void ghostty_inspector_set_content_scale(ghostty_inspector_t p0, double p1, double p2) {
  (void)0;
}

void ghostty_inspector_set_size(ghostty_inspector_t p0, uint32_t p1, uint32_t p2) {
  (void)0;
}

void ghostty_inspector_mouse_button(ghostty_inspector_t p0, ghostty_input_mouse_state_e p1, ghostty_input_mouse_button_e p2, ghostty_input_mods_e p3) {
  (void)0;
}

void ghostty_inspector_mouse_pos(ghostty_inspector_t p0, double p1, double p2) {
  (void)0;
}

void ghostty_inspector_mouse_scroll(ghostty_inspector_t p0, double p1, double p2, ghostty_input_scroll_mods_t p3) {
  (void)0;
}

void ghostty_inspector_key(ghostty_inspector_t p0, ghostty_input_action_e p1, ghostty_input_key_e p2, ghostty_input_mods_e p3) {
  (void)0;
}

void ghostty_inspector_text(ghostty_inspector_t p0, const char* p1) {
  (void)0;
}

bool ghostty_inspector_metal_init(ghostty_inspector_t p0, void* p1) {
  return false;
}

void ghostty_inspector_metal_render(ghostty_inspector_t p0, void* p1, void* p2) {
  (void)0;
}

bool ghostty_inspector_metal_shutdown(ghostty_inspector_t p0) {
  return false;
}

void ghostty_set_window_background_blur(ghostty_app_t p0, void* p1) {
  (void)0;
}

bool ghostty_benchmark_cli(const char* p0, const char* p1) {
  return false;
}

