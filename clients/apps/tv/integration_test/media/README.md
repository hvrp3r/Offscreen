# Test clips

Three-second clips used by the playback integration test. They contain only an ffmpeg test pattern and a 440 Hz tone, so they carry no third-party rights.

They were generated with:

```bash
SRC="-f lavfi -i testsrc=size=320x180:rate=25:duration=3 -f lavfi -i sine=frequency=440:duration=3"
ffmpeg $SRC -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest sample.mp4
ffmpeg $SRC -c:v libx264 -pix_fmt yuv420p -c:a libopus -shortest sample.mkv
ffmpeg $SRC -c:v libvpx-vp9 -b:v 200k -c:a libopus -shortest sample.webm
```
