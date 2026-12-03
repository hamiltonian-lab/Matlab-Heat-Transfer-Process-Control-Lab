"""Transport only: MATLAB owns acquisition, simulation, PID and any Modbus output.
Python stdlib HTTP server for student browsers on an isolated local LAN.
"""
import argparse, csv, io, json, math, os, pathlib, secrets, threading, time, uuid
from contextlib import contextmanager, nullcontext, suppress
from http import HTTPStatus
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs
from heartbeat_diagnostics import HeartbeatDiagnostics

if os.name == 'nt':
    import ctypes
    from ctypes import wintypes
    import msvcrt

    _kernel32 = ctypes.WinDLL('kernel32', use_last_error=True)
    _create_file = _kernel32.CreateFileW
    _create_file.argtypes = (
        wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, wintypes.LPVOID,
        wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE,
    )
    _create_file.restype = wintypes.HANDLE
    _close_handle = _kernel32.CloseHandle
    _close_handle.argtypes = (wintypes.HANDLE,)
    _close_handle.restype = wintypes.BOOL
    _INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value
    _GENERIC_READ = 0x80000000
    _FILE_SHARE_READ = 0x1
    _FILE_SHARE_WRITE = 0x2
    _FILE_SHARE_DELETE = 0x4
    _OPEN_EXISTING = 3
    _FILE_ATTRIBUTE_NORMAL = 0x80

ROOT = pathlib.Path(__file__).resolve().parent
RUNTIME = ROOT / 'runtime'
WWW = ROOT / 'www'
RUNTIME.mkdir(exist_ok=True)
COMMANDS = RUNTIME / 'inbox'
COMMANDS.mkdir(exist_ok=True)
CODES = RUNTIME / 'access_codes.json'
LOCK = threading.Lock()
SESSIONS = {}
HEARTBEAT_LOCKS = tuple(threading.Lock() for _ in range(4))


# Publish complete JSON files instead of exposing partial command data.
def atomic_json(path, obj):
    tmp = path.with_name(path.name + '.' + uuid.uuid4().hex + '.tmp')
    tmp.write_text(json.dumps(obj, separators=(',', ':')), encoding='utf-8')
    os.replace(tmp, path)


@contextmanager
# Allow concurrent status publication while a browser poll reads a snapshot.
def open_station_status(path):
    if os.name != 'nt':
        with path.open(encoding='utf-8') as stream:
            yield stream
        return

    # Permit MATLAB to publish the next snapshot while this handle reads the old one.
    handle = _create_file(
        os.fspath(path), _GENERIC_READ,
        _FILE_SHARE_READ | _FILE_SHARE_WRITE | _FILE_SHARE_DELETE,
        None, _OPEN_EXISTING, _FILE_ATTRIBUTE_NORMAL, None,
    )
    if handle == _INVALID_HANDLE_VALUE:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        descriptor = msvcrt.open_osfhandle(handle, os.O_RDONLY | os.O_BINARY | os.O_NOINHERIT)
    except BaseException:
        _close_handle(handle)
        raise
    try:
        with os.fdopen(descriptor, 'r', encoding='utf-8', closefd=False) as stream:
            yield stream
    finally:
        os.close(descriptor)


# Serialize each station heartbeat and publish by atomic replacement.
def write_heartbeat(station):
    path = RUNTIME / f'heartbeat{station}.txt'
    tmp = path.with_name(f'{path.name}.{os.getpid()}.part')
    with HEARTBEAT_LOCKS[station - 1]:
        timestamp = time.time()
        try:
            # Leave the previous heartbeat readable until its replacement is complete.
            tmp.write_text(str(timestamp), encoding='utf-8')
            os.replace(tmp, path)
        except OSError:
            with suppress(OSError):
                tmp.unlink(missing_ok=True)
            raise
    return timestamp


# Retain valid local station credentials across restarts.
def load_codes():
    # Four different 6-digit numeric student codes. Preserve valid existing codes
    # across restarts; automatically replace older long/alphanumeric codes.
    codes = None
    if CODES.exists():
        try:
            candidate = json.loads(CODES.read_text(encoding='utf-8'))
            values = [candidate['station'+str(i)] for i in range(1, 5)]
            if (all(isinstance(v, str) and len(v) == 6 and v.isascii() and v.isdigit()
                    for v in values) and len(set(values)) == 4):
                codes = candidate
        except (OSError, ValueError, TypeError, KeyError):
            pass
    if codes is None:
        selected = set()
        while len(selected) < 4:
            selected.add(f'{secrets.randbelow(900000) + 100000:06d}')
        codes = {'station'+str(i): code for i, code in enumerate(sorted(selected), 1)}
        atomic_json(CODES, codes)
    # Never return codes over HTTP; local instructor can view this file.
    (RUNTIME / 'ACCESS_CODES_FOR_INSTRUCTOR.txt').write_text(
        'Local classroom access codes (keep on central PC)\n\n' +
        '\n'.join(f'Station {i}: {codes["station"+str(i)]}' for i in range(1,5)) + '\n',
        encoding='utf-8')
    return codes

CREDENTIALS = load_codes()

class Handler(BaseHTTPRequestHandler):
    server_version = 'UnitOpsLocalBridge/1.0'
    def log_message(self, fmt, *args):
        # Hide cookies; avoid filling command window with polling output
        if not (self.path.startswith('/api/state') and args and str(args[1] if len(args)>1 else '') == '200'):
            super().log_message(fmt, *args)

    def send_json(self, obj, status=200, cookie=None):
        b = json.dumps(obj, allow_nan=False).encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(b)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('X-Frame-Options', 'DENY')
        if cookie:
            self.send_header('Set-Cookie', cookie)
        self.end_headers()
        self.wfile.write(b)

    def auth(self, poll=None):
        try:
            c=SimpleCookie(); c.load(self.headers.get('Cookie', ''))
            sid=c.get('lab_session').value if c.get('lab_session') else ''
            with LOCK:
                data=SESSIONS.get(sid)
            if data and data['until'] > time.time():
                if poll:
                    poll.fields.update(auth_result='accepted', station=data['station'])
                return data
            if poll:
                poll.fields['auth_result'] = 'expired' if data else ('unknown_session' if sid else 'missing_session')
                if data:
                    poll.fields['station'] = data['station']
        except Exception as exc:
            if poll:
                poll.fields['auth_result'] = 'auth_error'
                poll.error(exc)
        return None

    def state_response(self, poll, kind, body, status=200):
        if poll:
            poll.step('response')
            response = {'kind': kind, 'status': status, 'completed': False}
            poll.fields['responses'].append(response)
        self.send_json(body, status)
        if poll:
            response['completed'] = True

    # Authenticate, read station state, renew heartbeat and respond.
    def send_state(self):
        diagnostics = getattr(self.server, 'heartbeat_diagnostics', None)
        with diagnostics.poll(self.headers) if diagnostics else nullcontext() as poll:
            auth = self.auth(poll)
            if not auth:
                self.state_response(poll, 'unauthorized', {'error':'Sign in with the station code'}, 401)
                return
            station = auth['station']
            filename = RUNTIME / f'station{station}.json'
            try:
                if poll:
                    poll.step('status_read')
                with open_station_status(filename) as status_file:
                    raw = status_file.read()
                if poll:
                    poll.step('status_parse')
                v = json.loads(raw)
                # Never misrepresent an old measurement as live
                epoch = float(v.get('timestamp_epoch', 0))
                age = time.time() - epoch
                v['engine_online'] = bool(-5 < age < 6)
                v['age_s'] = round(max(0, age), 1)
                if poll:
                    poll.fields.update(
                        status_epoch_s=epoch if math.isfinite(epoch) else None,
                        status_age_s=age if math.isfinite(age) else None,
                        engine_online=v['engine_online'],
                    )
                    for name in ('output_armed', 'live_running'):
                        if isinstance(v.get(name), bool):
                            poll.fields[name] = v[name]
                    poll.step('heartbeat_write')
                # Browser poll doubles as a short-lived student heartbeat for MATLAB.
                heartbeat = write_heartbeat(station)
                if poll:
                    poll.heartbeat_written(heartbeat)
                self.state_response(poll, 'state', {'station':station, 'data':v})
            except (OSError, ValueError, TypeError) as exc:
                if poll:
                    poll.error(exc)
                self.state_response(poll, 'waiting', {'station':station, 'data':None,
                                                      'error':'Waiting for MATLAB master'})

    def read_body(self):
        n=int(self.headers.get('Content-Length', '0'))
        if n < 1 or n > 8192:
            raise ValueError('Invalid payload length')
        data=json.loads(self.rfile.read(n))
        if not isinstance(data, dict):
            raise ValueError('Expected JSON object')
        return data

    def do_GET(self):
        parsed=urlparse(self.path)
        path=parsed.path
        query=parse_qs(parsed.query)
        if path=='/api/health':
            self.send_json({'server':'ready','engine':'MATLAB owns control; this is HTTP transport only'})
            return
        if path=='/api/state':
            self.send_state()
            return
        if path=='/api/me':
            auth=self.auth();self.send_json({'station':auth['station'] if auth else None});return
        if path=='/api/export.csv':
            auth=self.auth()
            if not auth:
                self.send_json({'error':'Sign in first'},401);return
            mode=str(query.get('mode',['combined'])[0]).lower()
            if mode in ('simulation','live'):
                label='sim' if mode=='simulation' else 'live'
                pointer=RUNTIME / f'station{auth["station"]}_{label}_latest.txt'
                try:
                    name=pointer.read_text(encoding='utf-8').strip()
                    # Only names created by MATLAB's persistent logger, no paths.
                    expected=f'station{auth["station"]}_{label}_'
                    if (not name.startswith(expected) or not name.endswith('.csv')
                            or pathlib.PurePath(name).name != name):
                        raise ValueError('Invalid experiment file reference')
                    file=RUNTIME / 'experiment_logs' / name
                    download=name
                except (OSError,ValueError):
                    # Backward compatibility with older installations.
                    file=RUNTIME / f'station{auth["station"]}_{mode}.csv'
                    download=f'station{auth["station"]}_{mode}.csv'
            else:
                file=RUNTIME / f'station{auth["station"]}_history.csv'
                download=f'station{auth["station"]}_data.csv'
            try:
                b=file.read_bytes()
            except OSError:
                self.send_json({'error':'No data exported yet'},404);return
            self.send_response(200)
            self.send_header('Content-Type','text/csv')
            self.send_header('Content-Disposition',f'attachment; filename="{download}"')
            self.send_header('Content-Length',str(len(b)))
            self.send_header('Cache-Control','no-store')
            self.end_headers();self.wfile.write(b)
            return
        files={'/':'index.html','/index.html':'index.html','/style.css':'style.css','/app.js':'app.js'}
        name=files.get(path)
        if not name:
            self.send_error(404);return
        media={'index.html':'text/html; charset=utf-8','style.css':'text/css; charset=utf-8','app.js':'text/javascript; charset=utf-8'}[name]
        p=WWW / name
        try:b=p.read_bytes()
        except OSError:
            self.send_error(404);return
        self.send_response(200)
        self.send_header('Content-Type',media)
        self.send_header('Content-Length',str(len(b)))
        self.send_header('Cache-Control','no-cache')
        self.send_header('X-Content-Type-Options','nosniff')
        self.end_headers();self.wfile.write(b)

    def do_POST(self):
        path=urlparse(self.path).path
        try:
            data=self.read_body()
            if path=='/api/login':
                station=int(data.get('station',0));code=data.get('code','')
                if station not in (1,2,3,4) or not secrets.compare_digest(str(code),str(CREDENTIALS['station'+str(station)])):
                    self.send_json({'error':'Incorrect station or code'},403);return
                tok=secrets.token_urlsafe(36)
                with LOCK:
                    SESSIONS[tok]={'station':station,'until':time.time()+3600*6}
                self.send_json({'ok':True,'station':station},cookie=f'lab_session={tok}; HttpOnly; SameSite=Strict; Path=/; Max-Age=21600')
                return
            if path=='/api/logout':
                self.send_json({'ok':True},cookie='lab_session=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0');return
            if path!='/api/command':
                self.send_json({'error':'Unknown endpoint'},404);return
            sess=self.auth()
            if not sess:
                self.send_json({'error':'Login required'},401);return
            cmd=str(data.get('command',''))
            allowed={'settings','start_sim','pause_sim','reset_sim','start_live','stop_live','set_tuning','cooling_disturbance'}
            if cmd not in allowed:
                self.send_json({'error':'Unsupported command'},400);return
            # Browser has no station override: server decides from the session.
            payload={'station':sess['station'],'command':cmd,'at_epoch':time.time(),'id':uuid.uuid4().hex}
            if cmd=='settings':
                # The browser does not impose fixed simulation setpoint/PID ceilings.
                # MATLAB independently enforces the instructor's physical live trip.
                permitted={'setpoint':(None,None),'kp':(0,None),'ki':(0,None),'kd':(0,None),
                           'gain':(0,None),'tau':(0,None),'deadtime':(0,None),'window':(4,120)}
                vals={}
                for key,value in data.get('values',{}).items():
                    if key not in permitted: raise ValueError('Unknown setting '+str(key))
                    x=float(value)
                    lo,hi=permitted[key]
                    if (not math.isfinite(x) or (lo is not None and x<lo) or
                            (hi is not None and x>hi) or (key in ('gain','tau') and x==0)):
                        raise ValueError('Invalid setting '+key)
                    vals[key]=x
                payload['values']=vals
            if cmd=='set_tuning':
                method=data.get('method')
                if method not in ('zn_pi','zn_pid','imc_pi','manual','fuzzy'):
                    raise ValueError('Unknown tuning method')
                payload['method']=method
            atomic_json(COMMANDS/(payload['id']+'.json'),payload)
            self.send_json({'queued':True,'message':'Command delivered to MATLAB inbox; wait for status'})
        except (ValueError,TypeError,json.JSONDecodeError) as exc:
            self.send_json({'error':str(exc)},400)


# Start the transport service and optional local tracing.
def main():
    a=argparse.ArgumentParser()
    a.add_argument('--host',default='192.168.0.200');a.add_argument('--port',type=int,default=8088)
    opt=a.parse_args()
    with ThreadingHTTPServer((opt.host,opt.port),Handler) as server:
        diagnostics = None
        if os.environ.get('UNITOPS_HEARTBEAT_DIAGNOSTICS') == '1':
            diagnostics = HeartbeatDiagnostics(RUNTIME / 'heartbeat_diagnostics')
            server.heartbeat_diagnostics = diagnostics
        try:
            print(f'Browser bridge running at http://{opt.host}:{opt.port} (no Modbus in Python)',flush=True)
            server.serve_forever(poll_interval=.25)
        finally:
            if diagnostics:
                diagnostics.close()

if __name__=='__main__':main()
