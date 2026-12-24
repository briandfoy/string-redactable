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

subtest 'no backtrace' => sub {
	local $Carp::Verbose = 1;
	undef $warnings;
	$class->new( 'hunter2', { key => 'x' } ); my $line = __LINE__;
	like $warnings, qr/\AKey for \S+ is shorter/, 'saw warning about the key';
	like $warnings, qr/multiple\.t line $line\.$/, 'warning names the line that called new';
	unlike $warnings, qr/hunter2/, 'warning does not show the secret';
	};

subtest 'stack traces from handlers' => sub {
	require Carp;
	my $trace;
	local $SIG{__WARN__} = sub { $trace .= Carp::longmess( @_ ) };
	local $SIG{__DIE__}  = sub { $trace .= Carp::longmess( @_ ) };
	my %calls = (
		'short key'      => sub { $class->new( 'hunter2', { key => 'x' } ) },
		'wide key'       => sub { $class->new( 'hunter2', { key => "\x{1F42A}" x 20 } ) },
		'surrogate'      => sub { $class->new( "hunter2\x{D800}" ) },
		'not a hash'     => sub { $class->new( 'abcd', 'hunter2' ) },
		'extra argument' => sub { $class->new( 'abcd', {}, 'hunter2' ) },
		'function'       => sub { $class->can('new')->( 'hunter2' ) },
		);
	foreach my $name ( sort keys %calls ) {
		$trace = '';
		eval { $calls{$name}->() };
		like $trace, qr/\Q$class\E::new\((?:"\Q$class\E", )?"<redacted data>"(?:, "<redacted data>")*\)/,
			"$name: the trace has the placeholders";
		unlike $trace, qr/hunter2/, "$name: the trace does not show the secret";
		}

	my @arguments = ( 'hunter2', { key => 'k' x 20 } );
	$class->new( @arguments );
	is $arguments[0], 'hunter2', 'the caller\'s variable does not change';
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

subtest 'not a plain scalar' => sub {
	{ package Local::Stringy; use overload q("") => sub { 'hunter2' x 3 }, fallback => 1; }
	my @values = (
		[ 'redactable object', $class->new( 'hunter2' ) ],
		[ 'stringy object',    bless {}, 'Local::Stringy' ],
		[ 'array reference',   [ 'hunter2' ] ],
		[ 'scalar reference',  \ 'hunter2' ],
		[ 'glob',              *STDOUT ],
		);
	foreach my $value ( @values ) {
		my( $label, $thing ) = @$value;
		my %calls = (
			Argument => sub { $class->new( $thing ) },
			Key      => sub { $class->new( 'abcd', { key => $thing } ) },
			);
		foreach my $name ( sort keys %calls ) {
			my @warnings;
			local $SIG{__WARN__} = sub { push @warnings, @_ };
			my @result = $calls{$name}->();
			is scalar @result, 0, "$label as $name: new returns the empty list";
			is scalar @warnings, 1, "$label as $name: one warning";
			like $warnings[0], qr/\A$name (?:to|for) \S+ is not a plain scalar/, "$label as $name: saw warning";
			unlike $warnings[0], qr/hunter2|abcd/, "$label as $name: warning does not show the values";
			}
		}
	};

subtest 'numeric key' => sub {
	local $^W = 1;
	undef $warnings;
	my $obj = $class->new( 'abcd', { key => 12345678 } );
	is $obj->to_str_unsafe, 'abcd', 'numeric key roundtrips';
	ok ! defined $warnings, 'no warning for a numeric key';
	};

done_testing();
