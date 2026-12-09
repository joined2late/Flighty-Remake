import http.server,os,sys
root=sys.argv[1]; os.chdir(root)
class H(http.server.SimpleHTTPRequestHandler):
    def do_POST(s):
        n=os.path.basename(s.path); d=s.rfile.read(int(s.headers['Content-Length'])); open('out/'+n,'wb').write(d); s.send_response(200); s.end_headers()
    def end_headers(s): s.send_header('Cache-Control','no-store'); super().end_headers()
    def log_message(s,*a): pass
H.extensions_map['.js']='text/javascript'
http.server.ThreadingHTTPServer(('127.0.0.1',5191),H).serve_forever()
