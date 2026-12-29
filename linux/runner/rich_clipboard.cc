#include "rich_clipboard.h"

#include <gtk/gtk.h>

#include <cstring>

// What was copied last. The clipboard asks for it when something is pasted.
struct Contents {
  gchar* text;
  gchar* html;
};

enum Format : guint { kText, kHtml };

static void get_cb(GtkClipboard* clipboard, GtkSelectionData* selection,
                   guint format, gpointer user_data) {
  auto* contents = static_cast<Contents*>(user_data);
  if (format == kHtml) {
    gtk_selection_data_set(
        selection, gtk_selection_data_get_target(selection), 8,
        reinterpret_cast<const guchar*>(contents->html),
        static_cast<gint>(strlen(contents->html)));
  } else {
    gtk_selection_data_set_text(selection, contents->text, -1);
  }
}

static void clear_cb(GtkClipboard* clipboard, gpointer user_data) {
  auto* contents = static_cast<Contents*>(user_data);
  g_free(contents->text);
  g_free(contents->html);
  delete contents;
}

static gboolean copy(const gchar* text, const gchar* html) {
  auto* contents = new Contents{
      g_strdup(text),
      // Some programs guess another encoding without this
      g_strconcat("<meta http-equiv=\"content-type\" "
                  "content=\"text/html; charset=utf-8\">",
                  html, nullptr)};
  GtkTargetList* list = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add(list, gdk_atom_intern_static_string("text/html"), 0,
                      kHtml);
  gtk_target_list_add_text_targets(list, kText);
  gint count = 0;
  GtkTargetEntry* targets = gtk_target_table_new_from_list(list, &count);
  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  gboolean copied = gtk_clipboard_set_with_data(clipboard, targets, count,
                                                get_cb, clear_cb, contents);
  if (copied) {
    // So it can still be pasted after the app is closed
    gtk_clipboard_set_can_store(clipboard, nullptr, 0);
  } else {
    clear_cb(clipboard, contents);
  }
  gtk_target_table_free(targets, count);
  gtk_target_list_unref(list);
  return copied;
}

static const gchar* lookup_string(FlValue* args, const gchar* key) {
  if (fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return nullptr;
  FlValue* value = fl_value_lookup_string(args, key);
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING
             ? fl_value_get_string(value)
             : nullptr;
}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(fl_method_call_get_name(call), "copy") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    const gchar* text = lookup_string(args, "text");
    const gchar* html = lookup_string(args, "html");
    if (text != nullptr && html != nullptr && copy(text, html)) {
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new(
          "clipboard", "Unable to write to the clipboard", nullptr));
    }
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("Failed to respond: %s", error->message);
  }
}

void rich_clipboard_register(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "org.clintonveterinaryclinic.transcription.frontend/rich_clipboard",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, method_call_cb, nullptr,
                                            nullptr);
  g_object_set_data_full(G_OBJECT(view), "rich-clipboard", channel,
                         g_object_unref);
}
