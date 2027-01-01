use v6.d;
use nqp;
unit module Configuration::Utils;
use Configuration::Node;

my $lock = Lock.new;
my %builders;

# Different classes can have the same name, so the name can't be used as identifier
sub type-id(Mu \type) is export { nqp::objectid(nqp::decont(type)).Str }

sub ensure-node(Mu:U $class) is export {
    unless $class ~~ Configuration::Node {
        $class.^add_role: Configuration::Node;
        $class.^compose
    }
}

sub choose-pars(&block, :$parent, :$root) is export {
    my %pars is Set = &block.signature.params.grep({ .named }).map({ .name.substr(1) });
    %(
        |(:$parent if %pars<parent>),
        |(:$root   if %pars<root>),
    )
}

sub generate-builder-class(Configuration::Node:U $node) is export {
    $lock.protect: {
        my $key = type-id $node;
        # It's a type object, so //= would never find it
        %builders{$key} = build-builder-class $node unless %builders{$key}:exists;
        %builders{$key}
    }
}

# Value the attribute would have if the object was created with the data set so far
sub default-value(Mu $node, Attribute $attr) {
    my %data = %*DATA;
    # required attributes can still be set later
    for $node.^attributes.grep({ .has_accessor && .required }) {
        my $name = .name.substr: 2;
        %data{$name} := .type unless %data{$name}:exists;
    }
    my $value := quietly try $attr.get_value: $node.new: |%data;
    return $value without $!;
    $attr.name.starts-with('$') ?? $attr.type !! $attr.get_value($node.CREATE)
}

sub build-builder-class(Configuration::Node:U $node) {
    my $builder = Metamodel::ClassHOW.new_type: :name($node.^name ~ "Builder");
    $builder.^add_parent: $node;
    $builder.^add_method: "raku", my method {
      self.gist
    };
    $builder.^add_method: "gist", my method {
      do with self {
        join ",\n", do for self.^methods -> &meth {
            "{ &meth.name } => ???"
        }
      } else {
        "({ self.^name })"
      }
    };
    for $node.^attributes.grep(*.has_accessor) -> Attribute $attr (::T :$type, |) {
        my $name = $attr.name.substr: 2;
        my $meth = do if $attr.type !~~ Configuration::Node {
            $builder.^add_method: $name, method () is rw {
                Proxy.new:
                        FETCH => -> $self {
                            if %*DATA{$name}:exists {
                                %*DATA{$name}
                            } else {
                                my $value := default-value $node, $attr;
                                # Keep it if it can be changed in place (.array.push, for example)
                                %*DATA{$name} := $value
                                    if $value.defined && $value.WHICH !~~ ValueObjAt;
                                $value
                            }
                        },
                        STORE => -> $self, $value {
                            if $attr.type !~~ (Positional|Associative) && $value !~~ $attr.type {
                                note "error trying to assign '$value' into type {$attr.type.^name}";
                                X::TypeCheck::Assignment.new(got => $value, expected => $attr.type).throw;
                            }
                            if $attr.name.starts-with('$') {
                                %*DATA{$name} := $value<>
                            } else {
                                my $container := $attr.get_value: $node.CREATE;
                                $container.STORE: $value<>;
                                %*DATA{$name} := $container
                            }
                        }
            }
        } else {
            $builder.^add_method: $name, method (&block) {
                my $builder = generate-builder-class($attr.type);
                my %parent := %*DATA;
                {
                    my %*DATA;
                    block $builder, |choose-pars(&block, :%parent, :root(%*ROOT));
                    %parent{$name} = $attr.type.new(|%*DATA);
                }
            }
        }
        $meth.set_why: $_ with $attr.WHY;
    }
    $builder.^compose;
    $builder
}

sub get-nodes(Configuration::Node $root) is export {
    my %seen;
    my sub take-nodes(Mu \type) {
        return unless nqp::istype(type, Any);
        # A type can refer to itself, directly or not
        return if %seen{type-id type}++;
        take type if type ~~ Configuration::Node;
        take-nodes type.of if type ~~ Positional || type ~~ Associative;
        return unless type.HOW.^can: "attributes";
        take-nodes .type for type.^attributes;
    }
    CATCH { default { note $_ } }
    (gather take-nodes $root)
        .grep({ .^name })
        .map({ "{ .^name }Builder" => generate-builder-class $_ })
        .cache
}
