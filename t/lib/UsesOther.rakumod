unit module UsesOther;
use OtherConfig;

sub other-from-code(Str $code) is export { single-config-run :$code }
