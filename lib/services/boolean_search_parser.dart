/// Full MIT Libraries Boolean & Search Operator parser and evaluator used by
/// both the StowSlip encrypted Vault and `Help -> Search Help`.
///
/// Supported syntax (case-insensitive matching, uppercase or mixed operators):
/// - Boolean logic: `AND`, `OR`, `NOT`, unary `-`, implicit space `AND`
/// - Grouping: parentheses `(...)`
/// - Exact phrases: `"bottled water"`
/// - Truncation: `*` (0 or more characters, e.g. `med*`)
/// - Wildcards: `?` (exactly 1 character), `#` (0 or 1 character)
/// - Proximity: `word1 NEAR/n word2` (within `n` words in either order)
/// - Field qualifiers: `currency:`, `country:`, `tag:`, `expires:`, `barcode:`,
///   `mode:`, `amount:`, `section:`
class BooleanSearchQuery {
  BooleanSearchQuery._(this._root, this.rawQuery);

  final _SearchNode? _root;
  final String rawQuery;

  static BooleanSearchQuery parse(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return BooleanSearchQuery._(null, '');
    }
    final tokens = _tokenize(trimmed);
    if (tokens.isEmpty) {
      return BooleanSearchQuery._(null, trimmed);
    }
    final parser = _Parser(tokens);
    final node = parser.parseExpression();
    return BooleanSearchQuery._(node, trimmed);
  }

  /// Evaluates this query against [fullText] and structured [fields].
  bool matches({
    required String fullText,
    Map<String, String> fields = const {},
  }) {
    if (_root == null) return true;
    final doc = _SearchDocument(fullText: fullText, fields: fields);
    return _root.evaluate(doc);
  }

  static List<_Token> _tokenize(String input) {
    final tokens = <_Token>[];
    var i = 0;
    final len = input.length;

    while (i < len) {
      final ch = input[i];
      if (ch.trim().isEmpty) {
        i++;
        continue;
      }
      if (ch == '(') {
        tokens.add(const _Token(_TokenType.lparen, '('));
        i++;
        continue;
      }
      if (ch == ')') {
        tokens.add(const _Token(_TokenType.rparen, ')'));
        i++;
        continue;
      }
      if (ch == '"') {
        i++;
        final start = i;
        while (i < len && input[i] != '"') {
          i++;
        }
        final phrase = input.substring(start, i).trim();
        if (i < len && input[i] == '"') i++;
        if (phrase.isNotEmpty) {
          tokens.add(_Token(_TokenType.phrase, phrase));
        }
        continue;
      }
      if (ch == '-' && i + 1 < len && input[i + 1].trim().isNotEmpty) {
        tokens.add(const _Token(_TokenType.notOp, 'NOT'));
        i++;
        continue;
      }

      // Read a word or field:value token (supporting field:"quoted phrase").
      final start = i;
      while (i < len &&
          input[i].trim().isNotEmpty &&
          input[i] != '(' &&
          input[i] != ')' &&
          input[i] != '"') {
        i++;
      }
      var word = input.substring(start, i);

      // Handle field:"quoted phrase" immediately following `field:`.
      if (word.endsWith(':') && i < len && input[i] == '"') {
        final fieldName = word.substring(0, word.length - 1).toLowerCase();
        i++; // skip opening quote
        final pStart = i;
        while (i < len && input[i] != '"') {
          i++;
        }
        final pVal = input.substring(pStart, i).trim();
        if (i < len && input[i] == '"') i++;
        tokens.add(
          _Token(
            _TokenType.fieldTerm,
            pVal,
            fieldName: fieldName,
            isPhrase: true,
          ),
        );
        continue;
      }

      final upper = word.toUpperCase();
      if (upper == 'AND') {
        tokens.add(const _Token(_TokenType.andOp, 'AND'));
      } else if (upper == 'OR') {
        tokens.add(const _Token(_TokenType.orOp, 'OR'));
      } else if (upper == 'NOT') {
        tokens.add(const _Token(_TokenType.notOp, 'NOT'));
      } else if (RegExp(r'^NEAR/\d+$', caseSensitive: false).hasMatch(word)) {
        final dist = int.tryParse(word.split('/').last) ?? 3;
        tokens.add(_Token(_TokenType.nearOp, upper, nearDistance: dist));
      } else if (word.contains(':') &&
          !word.startsWith(':') &&
          !word.endsWith(':')) {
        final colonIdx = word.indexOf(':');
        final fieldName = word.substring(0, colonIdx).toLowerCase();
        final value = word.substring(colonIdx + 1);
        tokens.add(_Token(_TokenType.fieldTerm, value, fieldName: fieldName));
      } else {
        tokens.add(_Token(_TokenType.term, word));
      }
    }
    return tokens;
  }
}

enum _TokenType { lparen, rparen, andOp, orOp, notOp, nearOp, term, phrase, fieldTerm }

class _Token {
  const _Token(
    this.type,
    this.value, {
    this.fieldName,
    this.nearDistance,
    this.isPhrase = false,
  });

  final _TokenType type;
  final String value;
  final String? fieldName;
  final int? nearDistance;
  final bool isPhrase;
}

class _SearchDocument {
  _SearchDocument({
    required String fullText,
    required Map<String, String> fields,
  })  : lowerFullText = fullText.toLowerCase(),
        words = _extractWords(fullText.toLowerCase()),
        lowerFields = {
          for (final entry in fields.entries)
            entry.key.toLowerCase(): entry.value.toLowerCase(),
        };

  final String lowerFullText;
  final List<String> words;
  final Map<String, String> lowerFields;

  static List<String> _extractWords(String text) {
    return RegExp(r'[a-z0-9]+')
        .allMatches(text)
        .map((m) => m.group(0)!)
        .toList(growable: false);
  }
}

abstract class _SearchNode {
  bool evaluate(_SearchDocument doc);
}

class _OrNode implements _SearchNode {
  _OrNode(this.left, this.right);
  final _SearchNode left;
  final _SearchNode right;

  @override
  bool evaluate(_SearchDocument doc) => left.evaluate(doc) || right.evaluate(doc);
}

class _AndNode implements _SearchNode {
  _AndNode(this.left, this.right);
  final _SearchNode left;
  final _SearchNode right;

  @override
  bool evaluate(_SearchDocument doc) => left.evaluate(doc) && right.evaluate(doc);
}

class _NotNode implements _SearchNode {
  _NotNode(this.child);
  final _SearchNode child;

  @override
  bool evaluate(_SearchDocument doc) => !child.evaluate(doc);
}

class _NearNode implements _SearchNode {
  _NearNode(this.leftPattern, this.rightPattern, this.maxDistance);
  final String leftPattern;
  final String rightPattern;
  final int maxDistance;

  @override
  bool evaluate(_SearchDocument doc) {
    final leftRegex = _wildcardToWordRegex(leftPattern);
    final rightRegex = _wildcardToWordRegex(rightPattern);
    final leftPositions = <int>[];
    final rightPositions = <int>[];
    for (var i = 0; i < doc.words.length; i++) {
      if (leftRegex.hasMatch(doc.words[i])) leftPositions.add(i);
      if (rightRegex.hasMatch(doc.words[i])) rightPositions.add(i);
    }
    for (final lp in leftPositions) {
      for (final rp in rightPositions) {
        if (lp != rp && (lp - rp).abs() <= maxDistance) {
          return true;
        }
      }
    }
    return false;
  }
}

class _TermNode implements _SearchNode {
  _TermNode(
    this.pattern, {
    this.fieldName,
    this.isPhrase = false,
  });

  final String pattern;
  final String? fieldName;
  final bool isPhrase;

  @override
  bool evaluate(_SearchDocument doc) {
    final targetText = fieldName != null
        ? (doc.lowerFields[fieldName!] ?? '')
        : doc.lowerFullText;
    if (targetText.isEmpty) return false;

    final needle = pattern.toLowerCase();
    if (isPhrase) {
      return targetText.contains(needle);
    }

    final hasWildcard =
        needle.contains('*') || needle.contains('?') || needle.contains('#');
    if (hasWildcard) {
      final wordRegex = _wildcardToWordRegex(needle);
      final targetWords = fieldName != null
          ? _SearchDocument._extractWords(targetText)
          : doc.words;
      if (targetWords.any(wordRegex.hasMatch)) return true;
      // Also allow wildcard matching across punctuation-rich field values
      // (such as dates or barcode numbers).
      return _wildcardToSubstringRegex(needle).hasMatch(targetText);
    }

    return targetText.contains(needle);
  }
}

RegExp _wildcardToWordRegex(String pattern) {
  final escaped = _wildcardToRegexBody(pattern.toLowerCase());
  return RegExp('^$escaped\$');
}

RegExp _wildcardToSubstringRegex(String pattern) {
  final escaped = _wildcardToRegexBody(pattern.toLowerCase());
  return RegExp(escaped);
}

String _wildcardToRegexBody(String pattern) {
  final buf = StringBuffer();
  for (var i = 0; i < pattern.length; i++) {
    final ch = pattern[i];
    if (ch == '*') {
      buf.write('[a-z0-9_-]*');
    } else if (ch == '?') {
      buf.write('[a-z0-9_-]');
    } else if (ch == '#') {
      buf.write('[a-z0-9_-]?');
    } else {
      buf.write(RegExp.escape(ch));
    }
  }
  return buf.toString();
}

class _Parser {
  _Parser(this.tokens);

  final List<_Token> tokens;
  int pos = 0;

  bool get _isAtEnd => pos >= tokens.length;
  _Token get _peek => tokens[pos];

  _SearchNode? parseExpression() => _parseOr();

  _SearchNode? _parseOr() {
    var left = _parseAnd();
    while (!_isAtEnd && _peek.type == _TokenType.orOp) {
      pos++;
      final right = _parseAnd();
      if (left != null && right != null) {
        left = _OrNode(left, right);
      } else {
        left ??= right;
      }
    }
    return left;
  }

  _SearchNode? _parseAnd() {
    var left = _parseNot();
    while (!_isAtEnd) {
      if (_peek.type == _TokenType.andOp) {
        pos++;
        final right = _parseNot();
        if (left != null && right != null) {
          left = _AndNode(left, right);
        } else {
          left ??= right;
        }
      } else if (_startsPrimary(_peek.type)) {
        // Implicit AND between adjacent terms/groups.
        final right = _parseNot();
        if (left != null && right != null) {
          left = _AndNode(left, right);
        } else {
          left ??= right;
        }
      } else {
        break;
      }
    }
    return left;
  }

  bool _startsPrimary(_TokenType t) =>
      t == _TokenType.notOp ||
      t == _TokenType.lparen ||
      t == _TokenType.term ||
      t == _TokenType.phrase ||
      t == _TokenType.fieldTerm;

  _SearchNode? _parseNot() {
    if (!_isAtEnd && _peek.type == _TokenType.notOp) {
      pos++;
      final child = _parseNot();
      return child == null ? null : _NotNode(child);
    }
    return _parsePrimary();
  }

  _SearchNode? _parsePrimary() {
    if (_isAtEnd) return null;
    final tok = _peek;

    if (tok.type == _TokenType.lparen) {
      pos++;
      final inner = _parseOr();
      if (!_isAtEnd && _peek.type == _TokenType.rparen) {
        pos++;
      }
      return inner;
    }

    if (tok.type == _TokenType.term) {
      pos++;
      if (!_isAtEnd && _peek.type == _TokenType.nearOp) {
        final nearTok = _peek;
        pos++;
        if (!_isAtEnd &&
            (_peek.type == _TokenType.term ||
                _peek.type == _TokenType.phrase)) {
          final rightTok = _peek;
          pos++;
          return _NearNode(
            tok.value,
            rightTok.value,
            nearTok.nearDistance ?? 3,
          );
        }
      }
      return _TermNode(tok.value);
    }

    if (tok.type == _TokenType.phrase) {
      pos++;
      return _TermNode(tok.value, isPhrase: true);
    }

    if (tok.type == _TokenType.fieldTerm) {
      pos++;
      return _TermNode(
        tok.value,
        fieldName: tok.fieldName,
        isPhrase: tok.isPhrase,
      );
    }

    // Skip stray operator or closing parenthesis cleanly.
    pos++;
    return null;
  }
}
