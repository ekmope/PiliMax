import 'dart:io';

import 'package:dlna_dart/dlna.dart';
import 'package:dlna_dart/xmlParser.dart';
import 'package:flutter_test/flutter_test.dart';

DLNADevice deviceWithControlUrl(String path) => DLNADevice(
  DeviceInfo(
    'http://192.0.2.1:49152',
    'urn:schemas-upnp-org:device:MediaRenderer:1',
    'Test TV',
    [
      {
        'serviceType': 'urn:schemas-upnp-org:service:AVTransport:1',
        'serviceId': 'urn:upnp-org:serviceId:AVTransport',
        'controlURL': path,
      },
    ],
  ),
);

void main() {
  test('legacy Lebo control URL resolves before sending a cast request', () {
    final device = deviceWithControlUrl(
      '_urn:schemas-upnp-org:service:AVTransport_control',
    );

    expect(
      device.controlURL('AVTransport'),
      'http://192.0.2.1:49152/_urn:schemas-upnp-org:service:AVTransport_control',
    );
    expect(
      device.info.serviceList.single['controlURL'],
      '_urn:schemas-upnp-org:service:AVTransport_control',
    );
  });

  test('standard control URLs retain their original resolution', () {
    const root = 'http://192.0.2.1:49152';
    for (final path in [
      '/upnp/control/AVTransport',
      'upnp/control/AVTransport',
      'http://192.0.2.2:1234/control',
      'https://example.com/control',
    ]) {
      final device = deviceWithControlUrl(path);
      expect(
        device.controlURL('AVTransport'),
        Uri.parse(root).resolve(path).toString(),
      );
      expect(device.info.serviceList.single['controlURL'], path);
    }
  });

  test('all legacy services use the port advertised by the receiver', () {
    final device = DLNADevice(
      DeviceInfo(
        'http://192.0.2.1:54321',
        'urn:schemas-upnp-org:device:MediaRenderer:1',
        'Test TV',
        [
          for (final service in ['AVTransport', 'RenderingControl'])
            {
              'serviceType': 'urn:schemas-upnp-org:service:$service:1',
              'serviceId': 'urn:upnp-org:serviceId:$service',
              'controlURL': '_urn:schemas-upnp-org:service:${service}_control',
            },
        ],
      ),
    );
    for (final service in ['AVTransport', 'RenderingControl']) {
      expect(
        device.controlURL(service),
        'http://192.0.2.1:54321/_urn:schemas-upnp-org:service:${service}_control',
      );
    }
  });

  for (final base in ['', '/renderer']) {
    test(
      'legacy SOAP requests use the advertised base "$base" on the wire',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final requests = <String>[];
        server.listen((request) async {
          await request.drain<void>();
          requests.add('${request.method} ${request.uri.path}');
          request.response.write('OK');
          await request.response.close();
        });
        final device = DLNADevice(
          DeviceInfo(
            'http://127.0.0.1:${server.port}$base',
            'urn:schemas-upnp-org:device:MediaRenderer:1',
            'Test receiver',
            [
              for (final service in ['AVTransport', 'RenderingControl'])
                {
                  'serviceType': 'urn:schemas-upnp-org:service:$service:1',
                  'serviceId': 'urn:upnp-org:serviceId:$service',
                  'controlURL':
                      '_urn:schemas-upnp-org:service:${service}_control',
                },
            ],
          ),
        );
        await device.setUrl('http://example.test/a.mp4', title: 'demo');
        await device.play();
        await device.request('GetVolume', [1]);
        expect(requests, [
          'POST $base/_urn:schemas-upnp-org:service:AVTransport_control',
          'POST $base/_urn:schemas-upnp-org:service:AVTransport_control',
          'POST $base/_urn:schemas-upnp-org:service:RenderingControl_control',
        ]);
      },
    );
  }

  test('DIDL metadata stays escaped inside the SOAP text argument', () {
    final soap = XmlText.setPlayURLXml(
      'https://example.com/video.mp4?a=1&b=2',
      title: 'Test & TV',
      type: VideoMime.mp4,
    );
    expect(soap, contains('<CurrentURIMetaData>&lt;DIDL-Lite'));
    expect(soap, isNot(contains('<CurrentURIMetaData><DIDL-Lite')));
    expect(soap, contains('Test &amp;amp; TV'));
  });
}
