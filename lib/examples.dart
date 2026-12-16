class LibraryExample {
  const LibraryExample(this.title, this.spec, this.number) : blocks = null;

  /// A script built from library blocks: each block is [spec, input, ...].
  /// A spec starting with @ is a Snap! primitive (@receiveGo = green flag hat,
  /// @clear, @doWait). A list in an input is a reporter placed in that slot,
  /// and null keeps the slot's default.
  const LibraryExample.script(this.title, this.blocks)
      : spec = '',
        number = 0;
  final String title, spec;
  final int number;
  final List<List<Object?>>? blocks;
}

/// Examples that ship inside the built-in Numbers library: each one opens a
/// project with the library loaded and one example block in the scripting area.
const exampleGroups = <String, List<LibraryExample>>{
  'Fractions': [
    LibraryExample('Fraction 3/4 with unit pieces', 'fractions examples', 1),
    LibraryExample('Value written in the fraction', 'fractions examples', 2),
    LibraryExample('Improper fraction 5/3', 'fractions examples', 3),
    LibraryExample('Equivalent fractions, horizontal', 'fractions examples', 4),
    LibraryExample('Writing fractions', 'fractions examples', 5),
    LibraryExample('Simplifying 24/36 step by step', 'fractions examples', 6),
    LibraryExample('Equivalent fractions 7/23', 'fractions examples', 7),
    LibraryExample('Sums and differences', 'fractions examples', 8),
    LibraryExample('Mixed numbers', 'fractions examples', 9),
    LibraryExample('Multiplying fractions', 'fractions examples', 10),
    LibraryExample('Dividing fractions', 'fractions examples', 11),
    LibraryExample('Split by n/n multiplier', 'fractions examples', 12),
    LibraryExample('Bars with number line', 'fractions examples', 13),
    LibraryExample('Bars for multiply and divide', 'fractions examples', 14),
    LibraryExample('Labels on pieces', 'fractions examples', 15),
  ],
  'Numbers': [
    LibraryExample('Powers after ^', 'numbers examples', 1),
    LibraryExample('Squaring shortcut', 'numbers examples', 2),
    LibraryExample('Cubing shortcut', 'numbers examples', 3),
    LibraryExample('Roman number multiplication', 'numbers examples', 4),
    LibraryExample('Decimal to roman', 'numbers examples', 5),
    LibraryExample('Writing the rule of 3', 'numbers examples', 6),
    LibraryExample('Solving the rule of 3', 'numbers examples', 7),
    LibraryExample('Factors of 36 as rectangles', 'numbers examples', 8),
    LibraryExample('Factors of 100 with labels', 'numbers examples', 9),
  ],
  'Show numbers': [
    LibraryExample('Dienes blocks as clones', 'show numbers examples', 1),
    LibraryExample('Show dienes reports blocks', 'show numbers examples', 2),
    LibraryExample('Unbundling 100 into ten tens', 'show numbers examples', 3),
    LibraryExample('Decimal 4.561', 'show numbers examples', 4),
    LibraryExample('Number grid', 'show numbers examples', 5),
    LibraryExample('Rows x columns blocks', 'show numbers examples', 6),
    LibraryExample('Integer tokens', 'show numbers examples', 7),
    LibraryExample('Number line', 'show numbers examples', 8),
    LibraryExample('Integer multiplication staircase', 'show numbers examples', 9),
    LibraryExample('444 - 253 with Dienes', 'show numbers examples', 10),
    LibraryExample('3000 - 444 step by step', 'show numbers examples', 11),
    LibraryExample('The estimate way', 'show numbers examples', 12),
    LibraryExample('263 + 185 side by side', 'show numbers examples', 13),
    LibraryExample('AP ladder 2, 5, 8, 11, 14', 'show numbers examples', 14),
    LibraryExample('Sum of 3..21 rectangle', 'show numbers examples', 15),
    LibraryExample('Big numbers with zigzag', 'show numbers examples', 16),
  ],
  'Basic': [
    LibraryExample.script('Write the fraction 3/4', [<Object?>['write fraction', '3/4', 40]]),
    LibraryExample.script('Simplify 24/36 in steps', [<Object?>['write simplifying steps', '24/36', 30]]),
    LibraryExample.script('Simplest form as a value', [<Object?>['write fraction', <Object?>['simplest form', '24/36', false], 40]]),
    LibraryExample.script('HCF of 12 and 18', [<Object?>['write expression', <Object?>['HCF of', 12, 18], 40]]),
    LibraryExample.script('LCM of 4 and 6', [<Object?>['write expression', <Object?>['LCM of', 4, 6], 40]]),
    LibraryExample.script('Roman numeral of 2024', [<Object?>['write expression', <Object?>['roman numeral of', 2024], 40]]),
    LibraryExample.script('Square short cut 35', [<Object?>['square short cut', 35, 30]]),
    LibraryExample.script('Cube short cut 12', [<Object?>['cube short cut', 12, 30]]),
    LibraryExample.script('Draw the fraction 3/4', [<Object?>['draw fraction', '3/4']]),
    LibraryExample.script('Number grid 4 x 6', [<Object?>['draw number grid', 4, 6]]),
    LibraryExample.script('Factors of 12', [<Object?>['show factors', 12, true, false, 12]]),
  ],
  'Advanced': [
    LibraryExample.script('Draw 24/36, wait, then its simplest form', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['draw fraction', '24/36'], <Object?>['@doWait', 3], <Object?>['@clear'], <Object?>['draw fraction', <Object?>['simplest form', '24/36', false]]]),
    LibraryExample.script('Equivalent fractions of 2/3', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['draw equivalent fractions', '2/3', 4], <Object?>['@doWait', 3], <Object?>['write equivalent fractions', '2/3', 4, 25]]),
    LibraryExample.script('Bar 7/4 over a number line', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['draw fraction', '7/4', 'bar', null, null, 200], <Object?>['draw fraction number line', 0, 2, 4, 200, 'fractions']]),
    LibraryExample.script('AP ladder from a made list', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['show AP ladder', <Object?>['AP first', 3, 2, 8, 'whole numbers']]]),
    LibraryExample.script('AP sum of 3, 5, 7, ... 8 terms', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['show AP sum', <Object?>['AP first', 3, 2, 8, 'whole numbers']]]),
    LibraryExample.script('Dienes: 345 + 278', [<Object?>['show dienes', '345 + 278', 'auto']]),
    LibraryExample.script('Roman multiplication 14 x 12', [<Object?>['show roman multiplication', 14, 12]]),
    LibraryExample.script('Factors of 12 then 36', [<Object?>['@receiveGo'], <Object?>['@clear'], <Object?>['write expression', <Object?>['HCF of', 12, 36], 30], <Object?>['@doWait', 2], <Object?>['write expression', <Object?>['LCM of', 12, 36], 30]]),
  ],
};
