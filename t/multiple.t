use v5.20;
use utf8;
use open qw(:std :utf8);

use Test::More;
use Data::Dumper;

my $class = require './Makefile.PL';

my $warnings;
$SIG{__WARN__} = sub { $warnings = $_[0] };
my $warning_regex = qr/Possible unintended interpolation of a redactable string/;

subtest 'sanity' => sub {
	use_ok $class;
	can_ok $class, qw(new placeholder);
	isa_ok my $obj = $class->new('1234'), $class;

	ok defined $obj->placeholder, 'placeholder is defined';
	ok length $obj->placeholder, 'placeholder has a non-zero length';
	};


subtest 'two' => sub {
	my( $first_raw, $second_raw ) = qw( abcg 137 );
	my $first  = $class->new( $first_raw, { key => 'jklo'} );
	my $second = $class->new( $second_raw, { key => '6781'} );

	is $first->to_str_unsafe, $first_raw, 'first one roundtrips';
	is $second->to_str_unsafe, $second_raw, 'second one roundtrips';
	};

subtest 'short key' => sub {
	# the last one has as many characters as the key, but more bytes
	foreach my $secret ( 'abcdefgh', 'abcd', 'guð' ) {
		undef $warnings;
		my @result = $class->new( $secret, { key => 'jkl' } );
		is scalar @result, 0, 'new returns the empty list';
		like $warnings, qr/\AKey for \S+ is shorter/, 'saw warning about the key';
		unlike $warnings, qr/\Q$secret/, 'warning does not show the secret';
		}

	undef $warnings;
	my $same = $class->new( 'abc', { key => 'jkl' } );
	is $same->to_str_unsafe, 'abc', 'key of the same length works';
	ok ! defined $warnings, 'no warning for a key of the same length';
	};

subtest 'options not a hash reference' => sub {
	foreach my $opts ( 'hunter2', 1234, undef, [ 'hunter2' ] ) {
		undef $warnings;
		my @result = eval { $class->new( 'abcd', $opts ) };
		is $@, '', 'new does not die';
		is scalar @result, 0, 'new returns the empty list';
		like $warnings, qr/\ASecond argument to \S+ is not a hash reference/, 'saw warning about the argument';
		unlike $warnings, qr/hunter2|abcd|1234/, 'warning does not show the arguments';
		}
	};

subtest 'not called as a class method' => sub {
	my $new = $class->can('new');
	my @calls = (
		[ 'function with two arguments',   sub { $new->( 'hunter2', 'abcd' ) } ],
		[ 'function with three arguments', sub { $new->( 'hunter2', 'abcd', {} ) } ],
		[ 'undefined class',               sub { $new->( undef, 'abcd' ) } ],
		[ 'object method',                 sub { $class->new( 'hunter2' )->new( 'abcd' ) } ],
		);
	foreach my $call ( @calls ) {
		my( $label, $code ) = @$call;
		undef $warnings;
		my @result = $code->();
		is scalar @result, 0, "$label: new returns the empty list";
		like $warnings, qr/\A\S+::new must be called as a class method/, "$label: saw warning";
		unlike $warnings, qr/hunter2|abcd/, "$label: warning does not show the arguments";
		}

	@Local::Child::ISA = $class;
	isa_ok my $child = Local::Child->new( 'abcd' ), 'Local::Child';
	is $child->to_str_unsafe, 'abcd', 'a subclass still works';
	};

subtest 'numeric key' => sub {
	local $^W = 1;
	undef $warnings;
	my $obj = $class->new( 'abcd', { key => 12345678 } );
	is $obj->to_str_unsafe, 'abcd', 'numeric key roundtrips';
	ok ! defined $warnings, 'no warning for a numeric key';
	};

done_testing();
