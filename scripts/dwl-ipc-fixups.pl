#!/usr/bin/perl
# Reconstruye los dos bloques rechazados del parche IPC para el commit fijado.
# No se modifica protocols/dwl-ipc-unstable-v2.xml: su contenido es parte del
# contrato con Waybar y debe conservarse exactamente, incluido focused_geometry.
use strict;
use warnings;

my $dir = shift @ARGV // '.';
chdir $dir or die "dwl-ipc-fixups: no se puede entrar en $dir: $!\n";

sub slurp {
    my ($path) = @_;
    open my $fh, '<', $path or die "dwl-ipc-fixups: no se puede leer $path: $!\n";
    local $/;
    return <$fh>;
}

sub put_slurp {
    my ($path, $text) = @_;
    open my $fh, '>', $path or die "dwl-ipc-fixups: no se puede escribir $path: $!\n";
    print {$fh} $text or die "dwl-ipc-fixups: error escribiendo $path: $!\n";
    close $fh or die "dwl-ipc-fixups: error cerrando $path: $!\n";
}

sub occurrences {
    my ($text, $needle) = @_;
    my ($count, $offset) = (0, 0);
    while ((my $at = index($text, $needle, $offset)) >= 0) {
        $count++;
        $offset = $at + length($needle);
    }
    return $count;
}

sub check {
    my ($condition, $message) = @_;
    die "dwl-ipc-fixups: $message\n" if !$condition;
}

sub require_count {
    my ($text, $needle, $expected, $label) = @_;
    my $actual = occurrences($text, $needle);
    die "dwl-ipc-fixups: $label: se esperaban $expected coincidencias y hay $actual\n"
        if $actual != $expected;
}

sub added_lines {
    my ($hunk) = @_;
    my $result = '';
    for my $line (split /(?<=\n)/, $hunk) {
        next unless $line =~ /^\+(?!\+\+)/;
        $result .= substr($line, 1);
    }
    return $result;
}

my $rej = slurp('dwl.c.rej');
my @hunks = split /(?m)^@@ [^\n]*\n/, $rej;
shift @hunks; # cabeceras ---/+++ y preámbulo de patch
check(scalar(@hunks) == 2, 'el rechazo debe contener exactamente dos hunks');

my ($prototype_hunk, $implementation_hunk);
for my $hunk (@hunks) {
    if (index($hunk, "+static void dwl_ipc_manager_bind(") >= 0) {
        die "dwl-ipc-fixups: hunk de prototipos duplicado\n" if defined $prototype_hunk;
        $prototype_hunk = $hunk;
    }
    elsif (index($hunk, "+void\n+dwl_ipc_manager_bind(") >= 0) {
        die "dwl-ipc-fixups: hunk de implementación duplicado\n" if defined $implementation_hunk;
        $implementation_hunk = $hunk;
    }
}
die "dwl-ipc-fixups: no se reconocieron los dos hunks IPC esperados\n"
    if !defined $prototype_hunk || !defined $implementation_hunk;

my $prototypes = added_lines($prototype_hunk);
my $implementation = added_lines($implementation_hunk);
# Contar por el prefijo es más robusto que depender del espaciado de cada firma.
my $prototype_count = () = $prototypes =~ /^static .*dwl_ipc_/mg;
check($prototype_count == 11, 'el bloque de prototipos no tiene 11 declaraciones');

my @ipc_functions = qw(
    dwl_ipc_manager_bind dwl_ipc_manager_destroy dwl_ipc_manager_get_output
    dwl_ipc_manager_release dwl_ipc_output_destroy dwl_ipc_output_printstatus
    dwl_ipc_output_printstatus_to dwl_ipc_output_set_client_tags
    dwl_ipc_output_set_layout dwl_ipc_output_set_tags dwl_ipc_output_release
);
for my $name (@ipc_functions) {
    check(index($implementation, "\n$name(") >= 0 || $implementation =~ /^\Q$name\E\(/m,
        "la implementación no contiene $name");
}
require_count($implementation, 'zdwl_ipc_output_v2_send_focused_geometry', 1,
    'focused_geometry debe conservarse en la implementación');
# El parche reutiliza el guard de fullscreen. Aunque ambos eventos son
# since=2, usar el macro propio evita acoplar la geometría a otro evento.
my $geometry_guard = "if (wl_resource_get_version(ipc_output->resource) >= ZDWL_IPC_OUTPUT_V2_FULLSCREEN_SINCE_VERSION) {\n\t\tzdwl_ipc_output_v2_send_focused_geometry";
require_count($implementation, $geometry_guard, 1,
    'guard de focused_geometry no reconocido');
my $geometry_guard_fixed = "if (wl_resource_get_version(ipc_output->resource) >= ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION) {\n\t\tzdwl_ipc_output_v2_send_focused_geometry";
$implementation =~ s/\Q$geometry_guard\E/$geometry_guard_fixed/;
require_count($implementation, 'ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION', 1,
    'guard específico de focused_geometry');

my $old_focus = 'focusclient(focustop(monitor), 1);';
require_count($implementation, $old_focus, 2, 'llamadas antiguas a focusclient');
$implementation =~ s/\Q$old_focus\E/focusclient(focustop(monitor), NULL, 1);/g;
require_count($implementation, "\tarrange(selmon);", 1,
    'arrange(selmon) en set_client_tags');
$implementation =~ s/\tarrange\(selmon\);/\tarrange(monitor);/;

my $c = slurp('dwl.c');
my $prototype_anchor = "static Monitor *dirtomon(enum wlr_direction dir);\n";
require_count($c, $prototype_anchor, 1, 'ancla de prototipos');
my $at = index($c, $prototype_anchor);
substr($c, $at + length($prototype_anchor), 0, $prototypes);

# El commit fijado ya tiene la firma con LayerSurface. No se inserta el contexto
# antiguo del parche, solamente el bloque nuevo de funciones IPC.
my $focus_anchor = "void\nfocusclient(Client *c, LayerSurface *l, int lift)\n{";
require_count($c, $focus_anchor, 1, 'ancla de focusclient');
$at = index($c, $focus_anchor);
substr($c, $at, 0, $implementation);

my $global = "\twl_global_create(dpy, &zdwl_ipc_manager_v2_interface, 2, NULL, dwl_ipc_manager_bind);";
require_count($c, $global, 2, 'global IPC duplicado');
my $first = index($c, $global);
my $second = index($c, $global, $first + length($global));
substr($c, $second, length($global), '');

require_count($c, $old_focus, 0, 'llamadas antiguas restantes');
require_count($c, 'focusclient(focustop(monitor), NULL, 1);', 2,
    'llamadas IPC actualizadas');
require_count($c, $global, 1, 'global IPC final');
require_count($c, 'zdwl_ipc_output_v2_send_focused_geometry', 1,
    'envío focused_geometry final');
require_count($c, 'ZDWL_IPC_OUTPUT_V2_FOCUSED_GEOMETRY_SINCE_VERSION', 1,
    'guard final específico de focused_geometry');
for my $name (@ipc_functions) {
    require_count($c, "static void $name(", 1,
        "declaración única de $name");
    require_count($c, "\n$name(", 1,
        "definición única de $name");
}

my $xml = slurp('protocols/dwl-ipc-unstable-v2.xml');
require_count($xml, '<event name="focused_geometry"', 1,
    'evento focused_geometry en el XML');

put_slurp('dwl.c', $c);
print "dwl-ipc-fixups: prototipos, focusclient, global IPC y monitor corregidos; XML intacto\n";
