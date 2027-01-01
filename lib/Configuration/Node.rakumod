use v6.d;

# Identifies a value by its content, so equal lists and hashes have the same id
sub value-id(Mu $value is raw) is export {
    my $id = do given $value {
        when $_ ~~ List:D && !.is-lazy {
            "{ .^name }[{ .map(&value-id).join }]"
        }
        when Map:D {
            "{ .^name }\{{ .pairs.map({ value-id(.key) ~ value-id(.value) }).sort.join }}"
        }
        default { .WHICH.Str }
    }
    "{ $id.chars }:$id"
}

role Configuration::Node {
    multi method WHICH(::?CLASS:U:) {
        ValueObjAt.new: self.^name
    }

    multi method WHICH(::?CLASS:D:) {
        ValueObjAt.new:
                [
                    self.^name,
                    |(
                        self.^attributes.map({
                            |(
                                .name.substr(2),
                                .get_value(self).&value-id
                            )
                        })
                    ),
                ].join: "|"
    }
}
