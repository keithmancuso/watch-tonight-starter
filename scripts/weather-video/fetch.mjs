// Gathers one day of Berkeley weather for the daily Weather video: Open-Meteo hourly + daily (with yesterday for
// comparison), the US AQI, and the National Weather Service's point forecast and Area Forecast Discussion.
// Usage: node fetch.mjs [YYYY-MM-DD] > work/wx.json     (date defaults to today in America/Los_Angeles)
const LAT = 37.8715, LON = -122.273, TZ = "America/Los_Angeles", UA = { "User-Agent": "watch-tonight-weather-video" };
const today = new Intl.DateTimeFormat("en-CA", { timeZone: TZ }).format(new Date());
const date = process.argv[2] || today;
const get = async (url, text) => { const r = await fetch(url, { headers: UA }); if (!r.ok) throw new Error(`${r.status} ${url}`); return text ? r.text() : r.json(); };
const shift = (d, n) => new Date(Date.parse(d + "T12:00:00Z") + n * 864e5).toISOString().slice(0, 10);

const om = await get("https://api.open-meteo.com/v1/forecast?latitude=" + LAT + "&longitude=" + LON + "&timezone=" + encodeURIComponent(TZ) +
  "&temperature_unit=fahrenheit&wind_speed_unit=mph&precipitation_unit=inch&start_date=" + shift(date, -1) + "&end_date=" + shift(date, 1) +
  "&hourly=temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,is_day,wind_speed_10m,wind_gusts_10m,wind_direction_10m,cloud_cover,uv_index,visibility" +
  "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_probability_max,precipitation_sum,wind_speed_10m_max,wind_gusts_10m_max,wind_direction_10m_dominant");
const H = om.hourly, Dy = om.daily;
const hours = H.time.map((t, i) => ({
  date: t.slice(0, 10), h: +t.slice(11, 13), temp: H.temperature_2m[i], feels: H.apparent_temperature[i], pop: H.precipitation_probability[i] ?? 0,
  rain: H.precipitation[i] ?? 0, code: H.weather_code[i], isDay: H.is_day[i] === 1, wind: H.wind_speed_10m[i], gust: H.wind_gusts_10m[i],
  windDir: H.wind_direction_10m[i], cloud: H.cloud_cover[i], uv: H.uv_index[i] ?? 0, visMi: H.visibility[i] == null ? null : +(H.visibility[i] / 5280).toFixed(1),
}));
const day = i => ({
  date: Dy.time[i], code: Dy.weather_code[i], hi: Dy.temperature_2m_max[i], lo: Dy.temperature_2m_min[i], sunrise: Dy.sunrise[i].slice(11), sunset: Dy.sunset[i].slice(11),
  uvMax: Dy.uv_index_max[i], popMax: Dy.precipitation_probability_max[i], rain: Dy.precipitation_sum[i], windMax: Dy.wind_speed_10m_max[i],
  gustMax: Dy.wind_gusts_10m_max[i], windDir: Dy.wind_direction_10m_dominant[i],
});
const idx = Dy.time.indexOf(date);
if (idx < 0) throw new Error("no forecast for " + date);

let aqiMax = null;
try {
  const aq = await get("https://air-quality-api.open-meteo.com/v1/air-quality?latitude=" + LAT + "&longitude=" + LON + "&timezone=" + encodeURIComponent(TZ) +
    "&hourly=us_aqi&start_date=" + date + "&end_date=" + date);
  aqiMax = Math.max(...aq.hourly.us_aqi.filter(v => v != null));
} catch (e) { /* optional */ }

let nws = null, afd = null;
try {
  const pt = await get("https://api.weather.gov/points/" + LAT + "," + LON);
  const f = await get(pt.properties.forecast);
  nws = f.properties.periods.slice(0, 4).map(p => ({ name: p.name, text: p.detailedForecast }));
  const list = await get("https://api.weather.gov/products/types/AFD/locations/" + pt.properties.gridId);
  const prod = await get(list["@graph"][0]["@id"]);
  afd = { issued: prod.issuanceTime, text: prod.productText.slice(0, 6000) };
} catch (e) { /* the NWS API can be slow; Open-Meteo is enough */ }

console.log(JSON.stringify({
  date, place: "Berkeley", lat: LAT, lon: LON,
  hours: hours.filter(h => h.date === date).concat(hours.filter(h => h.date === shift(date, 1) && h.h < 7)),
  today: day(idx), yesterday: idx > 0 ? day(idx - 1) : null, aqiMax, nws, afd,
}, null, 1));
