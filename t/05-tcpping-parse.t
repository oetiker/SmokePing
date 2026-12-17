#!/usr/bin/env perl

# Verify Smokeping::probes::TCPPing::pingone() output parsing, including
# rounds where the first ping is lost (reported as "-" by tcpping -C).

use strict;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use lib "$FindBin::Bin/../lib";

use File::Temp ();

eval { require Smokeping::probes::TCPPing; 1 }
    or plan skip_all => "Smokeping::probes::TCPPing does not load: $@";

my $tmpdir = File::Temp->newdir;
my $mock   = "$tmpdir/mock-tcpping";

open(my $fh, '>', $mock) or BAIL_OUT("cannot create $mock: $!");
print $fh <<'SH';
#!/bin/sh
printf '%s\n' "$MOCK_TCPPING_OUT"
SH
close $fh;
chmod 0755, $mock or BAIL_OUT("chmod $mock: $!");

my $probe = bless {
    properties => { binary => $mock, pings => 3 },
    cfg        => { Database => { pings => 3 } },
    vars       => { t1 => { pings => 3 } },
    pingfactor => 1000,
    debug      => 0,
}, 'Smokeping::probes::TCPPing';

my $target = {
    addr => '1.1.1.1',
    tree => 't1',
    vars => { port => 443 },
};

my @cases = (
    {
        name   => 'all pings succeed',
        output => '1.1.1.1 : 1.25 1.10 1.20',
        expect => [ '1.1000000000e-03', '1.2000000000e-03', '1.2500000000e-03' ],
    },
    {
        name   => 'middle ping lost',
        output => '1.1.1.1 : 1.25 - 1.10',
        expect => [ '1.1000000000e-03', '1.2500000000e-03' ],
    },
    {
        name   => 'first ping lost (regression)',
        output => '1.1.1.1 : - 1.25 1.10',
        expect => [ '1.1000000000e-03', '1.2500000000e-03' ],
    },
    {
        name   => 'multiple leading pings lost',
        output => '1.1.1.1 : - - 2.50',
        expect => [ '2.5000000000e-03' ],
    },
    {
        name   => 'all pings lost',
        output => '1.1.1.1 : - - -',
        expect => [],
    },
    {
        name   => 'leading non-result line ignored and IPv6 host parsed',
        output => "warning: transient error\n2606:4700:4700::1111 : - 1.50 1.20",
        expect => [ '1.2000000000e-03', '1.5000000000e-03' ],
    },
    {
        name   => 'error output only',
        output => 'traceroute: bad destination',
        expect => [],
    },
);

for my $case (@cases) {
    local $ENV{MOCK_TCPPING_OUT} = $case->{output};
    my @got = $probe->pingone($target);
    is_deeply(\@got, $case->{expect}, $case->{name});
}

done_testing();
