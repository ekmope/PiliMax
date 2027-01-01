import 'package:PiliMax/pilimax/utils/external_uri_parser.dart';

const rootRpIdKey = 'comment_root_id';
const secondRpIdKey = 'comment_secondary_id';

final _decimalId = RegExp(r'^[0-9]+$');

int? _commentId(String? value) => value != null && _decimalId.hasMatch(value)
    ? ExternalUriParser.positiveInt(value)
    : null;

/// Missing IDs are valid. Reject malformed or conflicting values before any
/// route, web fallback or remote video resolution starts.
bool validCommentIds(Uri uri) {
  final params = uri.queryParametersAll;
  for (final key in [
    rootRpIdKey,
    secondRpIdKey,
    if (uri.scheme == 'bilibili' && uri.host == 'comment') 'anchor',
    if (uri.path.startsWith('/h5/comment/')) 'root',
  ]) {
    final values = params[key];
    if (values == null) continue;
    final id = _commentId(values.first);
    if (id == null || values.skip(1).any((value) => _commentId(value) != id)) {
      return false;
    }
  }
  return true;
}

(int? rootRpId, int? secondRpId) parseCommentId(
  Map<String, String> queryParameters,
) => (
  _commentId(queryParameters[rootRpIdKey]),
  _commentId(queryParameters[secondRpIdKey]),
);

Map<String, int> replyRouteArguments({
  int? rpid,
  int? rootRpId,
  int? secondRpId,
}) => {
  if (rpid != null) 'rpid': rpid,
  if (rootRpId != null) rootRpIdKey: rootRpId,
  if (secondRpId != null) secondRpIdKey: secondRpId,
};
