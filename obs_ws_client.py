#!/usr/bin/env python3
"""Clean OBS WebSocket 5.x client + add phone source."""
import json, socket, base64, os, struct, sys

HOST, PORT = '127.0.0.1', 4455

class OBS:
    def __init__(self):
        self.s = socket.create_connection((HOST, PORT), timeout=5)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall((f"GET / HTTP/1.1\r\nHost: {HOST}:{PORT}\r\n"
            "Upgrade: websocket\r\nConnection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        buf=b''
        while b'\r\n\r\n' not in buf: buf += self.s.recv(4096)
        assert b'101' in buf.split(b'\r\n')[0]
        self.buf = buf.split(b'\r\n\r\n',1)[1]
        # identify
        hello = self.recv()
        assert hello['op']==0, hello
        self.frame(1, {'rpcVersion':1})
        ident = self.recv()
        assert ident['op']==2, ident
        self.rid=0

    def _read(self,n):
        while len(self.buf)<n:
            d=self.s.recv(65536)
            if not d: raise EOFError
            self.buf+=d
        out,self.buf=self.buf[:n],self.buf[n:]
        return out

    def recv(self):
        while True:
            b1,b2=self._read(2)
            n=b2&0x7f
            if n==126: n=struct.unpack('>H',self._read(2))[0]
            elif n==127: n=struct.unpack('>Q',self._read(8))[0]
            if b2>>7:  # masked (shouldn't happen from server, but handle)
                m=self._read(4); data=self._read(n)
                data=bytes(b^m[i%4] for i,b in enumerate(data))
            else:
                data=self._read(n)
            try: return json.loads(data)
            except Exception: continue

    def frame(self,op,d):
        p=json.dumps({'op':op,'d':d}).encode()
        m=os.urandom(4); n=len(p)
        h=bytes([0x81])
        if n<126: h+=bytes([0x80|n])
        elif n<65536: h+=bytes([0x80|126])+struct.pack('>H',n)
        else: h+=bytes([0x80|127])+struct.pack('>Q',n)
        self.s.sendall(h+m+bytes(b^m[i%4] for i,b in enumerate(p)))

    def call(self,req,data=None):
        self.rid+=1
        self.frame(6, {'requestType':req,'requestId':self.rid,'requestData':data or {}})
        while True:
            msg=self.recv()
            if msg.get('op')==7 and msg['d'].get('requestId')==self.rid:
                d=msg['d']
                if not d.get('requestStatus',{}).get('result'):
                    raise RuntimeError(f"{req}: {d}")
                return d.get('responseData',{})

if __name__=='__main__':
    o=OBS()
    v=o.call('GetVersion')
    print('OBS version:',v.get('obsVersion'))
    sl=o.call('GetSceneList')
    print('current scene:',sl.get('currentProgramSceneName'))
    for s in sl.get('scenes',[]): print(' scene:',s['sceneName'])
