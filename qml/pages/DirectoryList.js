.pragma library
// Shared by Search and Top: turns directory results into rows.
function row(r, subscribed, highlight) {
    var bits = []
    if (r.author) bits.push(r.author)
    if (r.genre) bits.push(r.genre)
    if (r.count) bits.push(r.count + " eps")
    return { kind: "podcast", itemId: r.url, title: r.title, subtitle: bits.join(" · "),
             art: r.artwork || "", chip: subscribed ? "subscribed" : "", chipColor: highlight }
}
