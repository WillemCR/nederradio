.pragma library

var STATES = ["stopped", "connecting", "playing", "error"]
var GROUPS = ["own", "popular", "metal", "country", "rock", "pop", "hardstyle", "techno", "rap-rnb", "comedy-talk"]

function isId(value) {
  return typeof value === "string" && /^[a-z0-9-]{1,40}$/.test(value)
}

// One line of `nederradio status`, or null when it is not one.
function parseStatus(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (!raw || STATES.indexOf(raw.state) < 0) return null
  var volume = Number(raw.volume)
  return {
    state: raw.state,
    station: isId(raw.station) ? raw.station : "",
    last: isId(raw.last) ? raw.last : "",
    volume: isFinite(volume) ? Math.max(0, Math.min(100, Math.round(volume))) : 0,
    title: typeof raw.title === "string" ? raw.title.slice(0, 200) : "",
    favorites: Array.isArray(raw.favorites) ? raw.favorites.filter(isId) : []
  }
}

// The output of `nederradio list`.
function parseStations(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return [] }
  return Array.isArray(raw) ? raw.filter(function(s) {
    return s && isId(s.id) && typeof s.name === "string" && GROUPS.indexOf(s.group) >= 0
  }) : []
}

function fold(text) {
  return String(text).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

// Every typed word has to be in the name or the genre; "radio10" finds "Radio 10" too.
function matches(name, genre, query) {
  var folded = fold(name)
  var haystack = folded + " " + folded.replace(/[^a-z0-9]/g, "") + " " + fold(genre)
  return fold(query).split(/\s+/).every(function(word) { return haystack.indexOf(word) >= 0 })
}

// The list as shown: favourites first in the order they were added, then the
// other stations per group. `section` is set on the first row of each section.
// `genres` has the title of each group that can be searched for.
function rows(stations, favorites, query, genres) {
  var found = stations.filter(function(s) { return matches(s.name, genres[s.group] || "", query) })
  var out = []
  function add(section, list) {
    list.forEach(function(s, i) {
      out.push({ id: s.id, name: s.name, section: i === 0 ? section : "" })
    })
  }
  add("favorites", favorites.map(function(id) {
    return found.find(function(s) { return s.id === id })
  }).filter(Boolean))
  GROUPS.forEach(function(group) {
    add(group, found.filter(function(s) { return s.group === group && favorites.indexOf(s.id) < 0 }))
  })
  return out
}
