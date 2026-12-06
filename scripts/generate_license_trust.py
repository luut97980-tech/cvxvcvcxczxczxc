#!/usr/bin/env python3
"""Convert trusted PKCS#1 RSA PUBLIC DER into a compile-time header. Standard library only."""
import argparse,hashlib
from pathlib import Path

def tlv(data,at,tag):
    if at>=len(data) or data[at]!=tag:raise ValueError('Public DER không phải PKCS#1 RSA.')
    at+=1
    if at>=len(data):raise ValueError('DER bị cắt.')
    size=data[at];at+=1
    if size&128:
        n=size&127
        if not 1<=n<=4 or at+n>len(data):raise ValueError('DER length sai.')
        if data[at]==0:raise ValueError('DER length không tối giản.')
        size=int.from_bytes(data[at:at+n],'big');at+=n
        if size<128:raise ValueError('DER length không tối giản.')
    if at+size>len(data):raise ValueError('DER bị cắt.')
    return data[at:at+size],at+size

def generate(source,output):
    data=Path(source).read_bytes()
    if not 300<=len(data)<=1024:raise ValueError('Cần public key RSA-3072 PKCS#1 DER do máy chủ xuất.')
    body,end=tlv(data,0,0x30)
    if end!=len(data):raise ValueError('DER có dữ liệu thừa.')
    modulus,at=tlv(body,0,2);exponent,end=tlv(body,at,2)
    if end!=len(body) or len(modulus)!=385 or modulus[0]!=0 or int.from_bytes(modulus,'big').bit_length()!=3072 or exponent!=b'\x01\x00\x01':raise ValueError('Cần RSA-3072 với exponent 65537.')
    text='#pragma once\n#include <cstddef>\nnamespace vt::licenseTrust {\ninline constexpr bool configured=true;\ninline constexpr unsigned char bytes[]={'+','.join(str(v) for v in data)+'};\ninline constexpr const char* pkcs1Sha256="'+hashlib.sha256(data).hexdigest()+'";\n}\n'
    Path(output).write_text(text)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--public-key',default='ios_license_public_key.der');p.add_argument('--output',default='src/license_trust.hpp');a=p.parse_args()
    try:generate(a.public_key,a.output)
    except (OSError,ValueError) as e:p.exit(1,'Cần xuất khóa công khai từ hosting: python app.py export-ios-public\n'+str(e)+'\n')
