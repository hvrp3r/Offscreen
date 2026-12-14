FROM alpine:3.22

RUN apk add --no-cache samba \
    && adduser -D -H tester \
    && printf 'sample-password\nsample-password\n' | smbpasswd -a -s tester \
    && mkdir -p '/share/Movies/Sintel (2010)' '/share/Music/Artist/Album' \
    && seq 1 40000 > '/share/Movies/Sintel (2010)/Sintel (2010).mkv' \
    && echo audio > '/share/Music/Artist/Album/01 - Track #1.mp3' \
    && echo ignored > /share/notes.txt \
    && chmod -R a+rX /share

COPY smb.conf /etc/samba/smb.conf

EXPOSE 445
CMD ["smbd", "--foreground", "--no-process-group", "--debug-stdout"]
