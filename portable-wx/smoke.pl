use strict;
use warnings;
use Cwd qw(abs_path);
use Config;
use File::Spec;
use Alien::wxWidgets ();
use Wx qw(wxVERSION_STRING);
use Wx::Event ();

my ($edition, $wx_version) = @ARGV;
$wx_version //= '3.011';
die "Expected Wx version 3.010 or 3.011\n" unless $wx_version =~ /\A3\.01[01]\z/;
die "Expected wx or wx-pdl\n" unless defined $edition && $edition =~ /\Awx(?:-pdl)?\z/;
die "Unexpected Perl $^V / $Config{archname}\n"
    unless "$^V" eq 'v5.42.3' && $Config{archname} eq 'MSWin32-x64-multi-thread';
my $expected = abs_path(File::Spec->catfile('perl','bin','perl.exe'));
die "Unexpected Perl executable $^X\n" unless lc(abs_path($^X)) eq lc($expected);
die "Unexpected Alien::wxWidgets version\n" unless $Alien::wxWidgets::VERSION == 0.73;
die "Unexpected Wx or wxWidgets version\n" unless $Wx::VERSION == $wx_version && wxVERSION_STRING() =~ /\b3\.2\.8\b/;
print "Perl $^V, $Config{archname}, Alien::wxWidgets $Alien::wxWidgets::VERSION, Wx $Wx::VERSION, ", wxVERSION_STRING(), "\n";

if ($edition eq 'wx-pdl') {
    require PDL;
    require PDL::LinearAlgebra;
    my $vector = PDL->new([1, 2, 3, 4]);
    die "PDL sum is incorrect\n" unless $vector->sumover->sclr == 10;
    print "PDL $PDL::VERSION, PDL::LinearAlgebra $PDL::LinearAlgebra::VERSION, sum verified\n";
} else {
    die "Unexpected PDL installation\n" if eval { require PDL; 1 };
    die $@ unless $@ =~ /^Can't locate PDL\.pm /;
}

{
    package PortableWxSmokeApp;
    use base 'Wx::App';
    my $timer;
    our $event_seen;

    sub OnInit {
        my ($app) = @_;
        my $frame = Wx::Frame->new(undef, -1, 'Portable wxPerl smoke test');
        $app->SetTopWindow($frame);
        $frame->Show(1);
        $timer = Wx::Timer->new($frame, -1);
        Wx::Event::EVT_TIMER($frame, -1, sub {
            $event_seen = 1;
            $frame->Close(1);
        });
        die "Could not start Wx timer\n" unless $timer->Start(100, 1);
        return 1;
    }
}
my $app = PortableWxSmokeApp->new;
$app->MainLoop;
die "Wx GUI timer did not fire\n" unless $PortableWxSmokeApp::event_seen;
print "Portable $edition GUI test passed.\n";
