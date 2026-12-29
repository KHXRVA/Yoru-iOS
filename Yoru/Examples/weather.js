// @id example.weather
// @name Погода
// @version 1.0
// @author Yoru
// @description .погода Москва отправляет погоду в чат
// @permissions network, send

yoru.command("погода", async function (city, chat) {
  var response = await fetch("https://wttr.in/" + encodeURIComponent(city || "Moscow") + "?format=3&lang=ru");
  if (!response.ok) {
    yoru.toast("Погода недоступна");
    return null;
  }
  return (await response.text()).trim();
});
