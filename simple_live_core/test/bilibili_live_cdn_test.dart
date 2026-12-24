import 'package:simple_live_core/src/common/bilibili_live_cdn.dart';
import 'package:test/test.dart';

void main() {
  const ordinary1 = 'https://cn-a.bilivideo.com/live/stream.flv?token=mcdn';
  const ordinary2 = 'https://cn-b.bilivideo.cn/live/index.m3u8';
  const mcdn = 'https://cn-abc-MCDN.bilivideo.cn/live/stream.flv';
  const pcdn = 'https://pcdn.example.invalid/live/index.m3u8';

  test(
    'strict block excludes PCDN and preserves normal order and signatures',
    () {
      expect(
        selectBilibiliLiveUrls([
          mcdn,
          ordinary1,
          pcdn,
          ordinary2,
        ], blockPcdn: true),
        [ordinary1, ordinary2],
      );
    },
  );

  test('only PCDN candidates never trigger a hidden fallback', () {
    expect(selectBilibiliLiveUrls([mcdn, pcdn], blockPcdn: true), isEmpty);
  });

  test('opt-out restores candidates, normal CDN first and stable order', () {
    expect(
      selectBilibiliLiveUrls([
        mcdn,
        ordinary1,
        pcdn,
        ordinary2,
      ], blockPcdn: false),
      [ordinary1, ordinary2, mcdn, pcdn],
    );
  });

  test('malformed, non-http and duplicate candidates are rejected', () {
    expect(
      selectBilibiliLiveUrls([
        'not a url',
        'file:///tmp/video.flv',
        'https:///bad',
        ordinary1,
        ordinary1,
      ], blockPcdn: false),
      [ordinary1],
    );
  });

  test('hostname alone is classified, not signed parameters or path', () {
    expect(isBilibiliPcdnUrl(ordinary1), isFalse);
    expect(isBilibiliPcdnUrl(mcdn), isTrue);
    expect(isBilibiliPcdnUrl(pcdn), isTrue);
  });
}
