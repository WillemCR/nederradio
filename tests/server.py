# A radio server on a free local port, which it prints. The path picks how the
# stream behaves; every stream is the same quiet tone.
import http.server
import json
import subprocess
import time
import urllib.parse

TONE = subprocess.run(
    "ffmpeg -loglevel error -f lavfi -i sine=frequency=440:duration=10 -b:a 128k"
    " -write_xing 0 -id3v2_version 0 -f mp3 -".split(), check=True, stdout=subprocess.PIPE).stdout
RATE, BLOCK = 16000, 4000
TITLES = {
    "song": b"Artist - Song",
    "markup": b"<b>Bold</b> - <img src='http://evil/x'> & Co",
    "control": b"\x1b[31mRed\x07\tTab\nLine - \xe2\x80\xaeflip\xe2\x80\x8b",
    "long": b"x - " + b"x" * 900,
    "latin": "Beyonc\u00e9 - D\u00e9j\u00e0 Vu".encode("latin-1"),
    "same": b" test fm same - Test FM  SAME ",
    "empty": b"",
    "break": b"Ad break",
    "slogan": b"Test FM slogan - The Best Music",
    "show": b"Test FM show - Breakfast Show - Broadcaster",
    "advert": b"ADWTAG_30000 - THIS STATION WILL CONTINUE",
    "promo": b"Radio.FM - Radio.FM - WILL CONTINUE AFTER THIS BREAK",
    "dashes": b"- - -",
    "later": b"Later - Song",
}
# Sends the player on to a port of its own, for sound from anyone.
SDP = b"v=0\r\no=- 0 0 IN IP4 127.0.0.2\r\ns=x\r\nc=IN IP4 127.0.0.2\r\nt=0 0\r\nm=audio 45678 RTP/AVP 14\r\n"
opened = {}


def directory(kind, query):
    """What radio-browser.info answers, in the ways it can be wrong."""
    uuids = urllib.parse.parse_qs(query)["uuids"][0].split(",")
    if kind == "empty":
        return b""
    if kind == "junk":
        return b"<html>"
    stations = [{"stationuuid": u, "name": "x", "url_resolved": "https://example.com/" + u} for u in reversed(uuids)]
    if kind == "bad":
        for station, url in zip(stations, ["", None, "file:///etc/passwd", "https://a b", "https://a\nhttps://b", "https://" + "x" * 2001]):
            station["url_resolved"] = url
        del stations[6]["url_resolved"]
        del stations[7]
        stations.append({"stationuuid": "../../x", "url_resolved": "https://example.com/x"})
    return json.dumps(stations).encode()


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        name, _, about = self.path.strip("/").partition("/")
        opened[name] = opened.get(name, 0) + 1
        if name == "count":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(str(opened.get(about, 0)).encode())
            return
        if name == "directory":
            kind, _, query = about.partition("/json/stations/byuuid?")
            self.send_response(200)
            self.end_headers()
            return self.wfile.write(directory(kind, query))
        if name == "missing" or (name == "die" and opened[name] > 1):
            return self.send_error(404)
        if name == "hang":
            return time.sleep(60)
        if name == "refuse":
            return
        self.send_response(200)
        self.send_header("Content-Type", "audio/mpeg")
        self.send_header("icy-name", "Test FM " + name)
        self.send_header("icy-metaint", str(BLOCK))
        if name == "sdp":
            self.send_header("Content-Length", str(len(SDP)))
            self.end_headers()
            return self.wfile.write(SDP)
        self.end_headers()
        meta = b"StreamTitle='" + TITLES[name] + b"';" if name in TITLES else b""
        meta += b"\0" * (-len(meta) % 16)
        titled = 3 * RATE if name == "later" else 0
        start, sent = time.time(), 0
        try:
            while True:
                at = sent % len(TONE)
                block = (TONE + TONE)[at:at + BLOCK]
                self.wfile.write(block + (bytes([len(meta) // 16]) + meta if sent == titled else b"\0"))
                sent += BLOCK
                if name == "crumbs" or (name == "die" and sent > 3 * RATE):
                    return
                if name == "stall" and sent > 3 * RATE:
                    return time.sleep(60)
                if name == "drop" and opened[name] == 1 and sent > 3 * RATE:
                    return
                time.sleep(max(0, sent / RATE - 2 - (time.time() - start)))
        except OSError:
            pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print(server.server_port, flush=True)
server.serve_forever()
