use v6.d;

class ServerConfig {
    has Int $.a     = 1;
    has Int $.b     = $!a * 2;
    has     @.hosts = <x y>;
}

use Configuration ServerConfig;
