final _wrapper = RegExp(r'\b\w+Failure\(');
final _technical = RegExp(
  r'[\s:(]*\b(?:[A-Z]\w*[a-z](?:Error|Exception)|Exception|Bad state|'
  r'Instance of|type .* is not a subtype)\b.*$',
  dotAll: true,
);

/// What to tell people about an error.
///
/// Failures often carry the text of the exception behind them, which helps in
/// the log but means nothing on the screen: "Failed to get accounts:
/// HiveError: Box has already been closed." becomes "Failed to get accounts".
String plainMessage(
  String? message, [
  String fallback = 'Something went wrong. Please try again.',
]) {
  if (message == null) return fallback;
  final wrapped = _wrapper.hasMatch(message);
  var text = message.replaceAll(_wrapper, '').replaceFirst(_technical, '');
  if (wrapped && text.endsWith(')')) text = text.substring(0, text.length - 1);
  text = text.replaceFirst('Database Error: ', '').trim();
  return text.isEmpty ? fallback : text;
}
