setv () 
{ 
    python -c "import sys,re;p='app.py';s=open(p).read();s=re.sub(r'\| v\d', '| '+sys.argv[1], s);open(p,'w',newline='\n').write(s)" "$1";
    grep -n return app.py
}
