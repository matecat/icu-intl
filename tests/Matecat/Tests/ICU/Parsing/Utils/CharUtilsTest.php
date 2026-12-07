<?php

namespace Matecat\Tests\ICU\Parsing\Utils;

use Matecat\ICU\MessagePattern;
use Matecat\ICU\Parsing\ParseContext;
use Matecat\ICU\Parsing\Utils\CharUtils;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

final class CharUtilsTest extends TestCase
{
    /**
     * @return array<string, array{0: ?string, 1: bool}>
     */
    public static function argTypeCharProvider(): array
    {
        return [
            'lowercase letter' => ['a', true],
            'uppercase letter' => ['Z', true],
            'digit zero' => ['0', false],   // empty('0') is true: must not rely on empty()
            'digit' => ['7', false],
            'empty string' => ['', false],
            'null' => [null, false],
            'whitespace' => [' ', false],
            'comma' => [',', false],
        ];
    }

    #[Test]
    #[DataProvider('argTypeCharProvider')]
    public function testIsArgTypeChar(?string $c, bool $expected): void
    {
        self::assertSame($expected, CharUtils::isArgTypeChar($c));
    }

    private static function context(string $msg): ParseContext
    {
        $ctx = new ParseContext(MessagePattern::APOSTROPHE_DOUBLE_OPTIONAL);
        $ctx->preParse($msg);
        return $ctx;
    }

    /**
     * Positions are character offsets: multibyte text before the start index must not shift them.
     *
     * @return array<string, array{0: string, 1: int, 2: int, 3: int}>
     */
    public static function skipProvider(): array
    {
        $ph = '<ph id="mtc_1" ctype="x-html" equiv-text="base64:Jmx0O2ImZ3Q7"/>';
        $phLength = mb_strlen($ph);

        // message, start index, end of the white space, end of the identifier
        return [
            'white space after an accented letter' => ["é \t\u{2028}x", 1, 4, 1],
            'middle dot is an identifier character' => ['a·name}', 1, 1, 6],
            'white space after an emoji' => ['😀 😀x {', 1, 2, 1],
            'emoji is an identifier character' => ['😀 😀x {', 2, 2, 4],
            'digits inside an NBSP entity' => ['a&#160;{x}', 3, 3, 6],
            'white space up to the end of the message' => ['é  ', 1, 3, 1],
            'white space after a base64 ph tag' => [$ph . ' {name}', $phLength, $phLength + 1, $phLength],
            'identifier after a base64 ph tag' => [$ph . ' {name}', $phLength + 2, $phLength + 2, $phLength + 6],
            'start at the end of the message' => ['é', 1, 1, 1],
        ];
    }

    #[Test]
    #[DataProvider('skipProvider')]
    public function testSkipWhiteSpaceAndIdentifier(string $msg, int $index, int $whiteSpaceEnd, int $identifierEnd): void
    {
        $ctx = self::context($msg);

        self::assertSame($whiteSpaceEnd, CharUtils::skipWhiteSpace($ctx, $index));
        self::assertSame($identifierEnd, CharUtils::skipIdentifier($ctx, $index));
    }

    /**
     * The skip functions walk the characters one by one: they must accept exactly the
     * characters the Pattern_White_Space and Pattern_Syntax regex classes accept.
     */
    #[Test]
    public function testSkipFunctionsMatchThePatternClasses(): void
    {
        $whiteSpace = '#\G[' . CharUtils::PATTERN_WHITE_SPACE . ']+#u';
        $identifier = '#\G[^' . CharUtils::PATTERN_WHITE_SPACE . CharUtils::PATTERN_IDENTIFIER . ']+#u';
        $offset = strlen('é');
        $mismatches = [];

        for ($cp = 0; $cp <= 0x10FFFF; $cp++) {
            if (($cp >= 0xD800 && $cp <= 0xDFFF) || ($cp > 0xFFFF && $cp % 251 !== 0)) {
                continue; // surrogates are not valid UTF-8; sample the supplementary planes
            }
            $c = mb_chr($cp, 'UTF-8');
            $msg = 'é' . $c . $c . '}';
            $ctx = self::context($msg);

            $expectedWhiteSpace = preg_match($whiteSpace, $msg, $m, 0, $offset) ? 1 + mb_strlen($m[0]) : 1;
            $expectedIdentifier = preg_match($identifier, $msg, $m, 0, $offset) ? 1 + mb_strlen($m[0]) : 1;

            if (CharUtils::skipWhiteSpace($ctx, 1) !== $expectedWhiteSpace
                || CharUtils::skipIdentifier($ctx, 1) !== $expectedIdentifier) {
                $mismatches[] = sprintf('U+%04X', $cp);
            }
        }

        self::assertSame([], $mismatches);
    }

    /**
     * @return array<string, array{0: string, 1: int, 2: int|false}>
     */
    public static function indexOfProvider(): array
    {
        return [
            'apostrophe after an emoji' => ["😀 'é' {x}", 0, 2],
            'closing apostrophe after an accented letter' => ["😀 'é' {x}", 3, 4],
            'apostrophe after NBSP entity and middle dot' => ["a·&#160;'x'", 0, 8],
            'no apostrophe left' => ["😀 'é' {x}", 5, false],
            'offset at the end of the message' => ["é'", 2, false],
        ];
    }

    #[Test]
    #[DataProvider('indexOfProvider')]
    public function testIndexOf(string $msg, int $offset, int|false $expected): void
    {
        self::assertSame($expected, CharUtils::indexOf(self::context($msg), "'", $offset));
    }
}
