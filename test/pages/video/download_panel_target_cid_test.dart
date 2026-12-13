import 'package:PiliMax/pages/video/controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a real UGC season prefers its selected episode CID', () {
    expect(
      resolveDownloadPanelTargetCid(
        isUgc: true,
        hasUgcSeason: true,
        seasonCid: 20,
        currentCid: 10,
      ),
      20,
    );
  });

  test('a stale season CID does not override an ordinary UGC part', () {
    expect(
      resolveDownloadPanelTargetCid(
        isUgc: true,
        hasUgcSeason: false,
        seasonCid: 20,
        currentCid: 10,
      ),
      10,
    );
  });

  test('a missing season CID falls back to the current CID', () {
    expect(
      resolveDownloadPanelTargetCid(
        isUgc: true,
        hasUgcSeason: true,
        seasonCid: null,
        currentCid: 10,
      ),
      10,
    );
  });

  test('PGC selection always uses the current CID', () {
    expect(
      resolveDownloadPanelTargetCid(
        isUgc: false,
        hasUgcSeason: false,
        seasonCid: 20,
        currentCid: 10,
      ),
      10,
    );
  });
}
