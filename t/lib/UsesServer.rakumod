unit module UsesServer;
use ServerConfig;

sub server-from-code(Str $code) is export { single-config-run :$code }
sub current-server is export { get-config }
