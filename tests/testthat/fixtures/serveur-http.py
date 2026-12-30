# Serveur HTTP local (requêtes partielles) pour les tests de lecture : sert le
# dossier donné, écrit son port et son numéro de processus dans le fichier
# donné, et s'arrête seul au bout de 5 minutes.
import http.server, os, re, sys, threading

racine, fiche = sys.argv[1], sys.argv[2]


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def do_HEAD(self):
        self.repondre(False)

    def do_GET(self):
        self.repondre(True)

    def repondre(self, corps):
        p = os.path.join(racine, os.path.basename(self.path.split("?")[0]))
        if not os.path.isfile(p):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        with open(p, "rb") as f:
            d = f.read()
        r = self.headers.get("Range")
        a, b = 0, len(d) - 1
        if r:
            m = re.match(r"bytes=(\d+)-(\d*)", r)
            a = int(m[1])
            b = min(b, int(m[2]) if m[2] else b)
        self.send_response(206 if r else 200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(b - a + 1))
        if r:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (a, b, len(d)))
        self.end_headers()
        if corps:
            self.wfile.write(d[a : b + 1])


s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
s.daemon_threads = True
with open(fiche + ".tmp", "w") as f:
    f.write("%d\n%d\n" % (s.server_address[1], os.getpid()))
os.rename(fiche + ".tmp", fiche)
threading.Timer(300, os._exit, (0,)).start()
s.serve_forever()
