/// Shares [amount] so that the parts add up to it exactly. What does not divide
/// goes to the first people, a cent each: 10.00 becomes 3.34, 3.33 and 3.33.
Map<String, double> splitEqually(double amount, List<String> userIds) {
  final cents = (amount * 100).round();
  final share = cents ~/ userIds.length;
  final extra = cents % userIds.length;
  return {
    for (final (index, id) in userIds.indexed)
      id: (share + (index < extra ? 1 : 0)) / 100,
  };
}
