import Foundation

let yoruEnglishPlugins: [String] = [
#"""
// @id yoru.reminders
// @name Reminders
// @version 1.0
// @author Yoru
// @description .remind 10m turn off the kettle sends a notification even when Yoru is closed. Time: s, m, h, d.

var units = { "s": 1, "m": 60, "h": 3600, "d": 86400 };

function remind(args) {
  var match = /^(\d+)\s*([a-z])[a-z]*\s+([\s\S]+)$/i.exec(args);
  var unit = match && units[match[2].toLowerCase()];
  if (!unit) {
    yoru.toast("Example: .remind 10m turn off the kettle");
    return null;
  }
  yoru.notify("Reminder", match[3], Number(match[1]) * unit);
  yoru.toast("Reminder in " + match[1] + " " + match[2]);
  return null;
}

yoru.command("remind", remind);
"""#,
#"""
// @id yoru.templates
// @name Templates
// @version 1.0
// @author Yoru
// @description .t name sends the saved text, .t+ name text saves it, .t- name deletes it, .t shows the list

function find(name) { return yoru.get("items", {})[name.toLowerCase()]; }

yoru.command("t+", function (args) {
  var match = /^(\S+)\s+([\s\S]+)$/.exec(args);
  if (!match) {
    yoru.toast("Example: .t+ address 1 Main Street");
    return null;
  }
  var items = yoru.get("items", {});
  items[match[1].toLowerCase()] = match[2];
  yoru.set("items", items);
  yoru.toast("Saved: " + match[1]);
  return null;
});

yoru.command("t-", function (args) {
  var items = yoru.get("items", {});
  delete items[args.trim().toLowerCase()];
  yoru.set("items", items);
  yoru.toast("Deleted: " + args.trim());
  return null;
});

yoru.command("t", function (args) {
  var name = args.trim();
  if (!name) {
    var names = Object.keys(yoru.get("items", {}));
    yoru.alert("Templates", names.length ? names.join("\n") : "Nothing here yet");
    return null;
  }
  if (find(name) === undefined) {
    yoru.toast("No template " + name);
    return null;
  }
  return find(name);
});
"""#,
#"""
// @id yoru.deleted
// @name Who Deleted
// @version 1.0
// @author Yoru
// @description Tells you when the other person deletes a message
// @permissions messages

yoru.settings([
  { key: "private", type: "switch", title: "Private Chats Only", default: true }
]);

var waiting = {};

yoru.on("deleted", function (message) {
  if (message.isOutgoing || (yoru.get("private") && message.chatId < 0)) {
    return;
  }
  var list = waiting[message.chatId];
  if (list) {
    list.push(message);
    return;
  }
  list = waiting[message.chatId] = [message];
  setTimeout(function () {
    delete waiting[message.chatId];
    var texts = list.slice(0, 3).map(function (item) { return item.text || "No text"; });
    yoru.notify(message.chatTitle + ": deleted messages: " + list.length, texts.join("\n"));
  }, 2000);
});
"""#,
#"""
// @id example.autoreply
// @name Auto-Reply
// @version 1.1
// @author Yoru
// @description Answers the first private message while it is on
// @permissions messages, send

yoru.settings([
  { key: "text", type: "text", title: "Reply Text", default: "I'm busy now, I'll reply later" }
]);

var answered = {};

yoru.on("message", function (message) {
  var isPrivate = message.chatId > 0 && message.authorId === message.chatId;
  if (message.isOutgoing || !isPrivate || answered[message.chatId]) {
    return;
  }
  answered[message.chatId] = true;
  yoru.send(message.chatId, yoru.get("text"), { replyTo: message.id });
});
"""#,
#"""
// @id example.replace
// @name Auto-Replace
// @version 1.0
// @author Yoru
// @description Turns -> into an arrow and -- into a dash when you send

yoru.on("send", function (message) {
  return message.text.replace(/->/g, "\u2192").replace(/--/g, "\u2014");
});
"""#,
#"""
// @id example.calc
// @name Calculator
// @version 1.0
// @author Yoru
// @description .calc 2+2*2 sends the answer

yoru.settings([{ key: "full", type: "switch", title: "Show the Expression", default: true }]);

yoru.command("calc", function (args) {
  if (!/^[0-9+*().,%/ -]+$/.test(args)) {
    yoru.toast("Only numbers and + - * / ( )");
    return null;
  }
  var result = Function("return (" + args.replace(/,/g, ".") + ")")();
  return yoru.get("full") ? args + " = " + result : String(result);
});
"""#,
#"""
// @id example.weather
// @name Weather
// @version 1.0
// @author Yoru
// @description .weather London sends the weather to the chat
// @permissions network, send

yoru.command("weather", async function (city) {
  var response = await fetch("https://wttr.in/" + encodeURIComponent(city || "London") + "?format=3");
  if (!response.ok) {
    yoru.toast("The weather is not available");
    return null;
  }
  return (await response.text()).trim();
});
"""#,
#"""
// @id example.words
// @name Word Counter
// @version 1.0
// @author Yoru
// @description A message menu item that counts words and characters

yoru.menu("Count Words", function (message) {
  var words = message.text.trim().split(/\s+/).filter(Boolean).length;
  yoru.toast(words + " words, " + message.text.length + " characters");
});
"""#,
]
