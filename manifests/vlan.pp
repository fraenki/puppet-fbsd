# @summary Manage a FreeBSD VLAN interface via rc.conf(5)
#
# Adds the VLAN to `vlans_<vlandev>`, sets `create_args_<vlan>` with the tag and
# writes the address in `ifconfig_<vlan>`. rc.d/netif creates the VLAN after it
# has configured the parent.
#
# @param vlan_id
#   The 802.1Q VLAN tag.
# @param vlandev
#   The parent interface the VLAN is attached to. It must be configured and up,
#   e.g. a lagg or an interface managed by fbsd::interface with
#   `method => 'manual'`.
# @param ensure
#   Whether the variables should be present or absent.
# @param pcp
#   The 802.1p priority code point.
# @param method
#   `static`, `dhcp` or `manual` addressing.
# @param family
#   Address family for a static address.
# @param ipaddress
#   The static address, without prefix length.
# @param netmask
#   The prefix length for the static address.
# @param mtu
#   The interface MTU.
# @param options
#   Extra ifconfig(8) arguments.
# @param onboot
#   When false, the interface is configured but not started at boot (`NOAUTO`).
# @param apply
#   Apply changes to the running system, followed by `service routing restart`.
#   A change of `vlan_id`, `vlandev` or `pcp` destroys and recreates the VLAN and
#   starts it with `service netif start <vlan>`; a change of the addressing runs
#   `service netif restart <vlan>`, as does a restart of a lagg, VLAN or bridge
#   given as `vlandev`. Not done for a VLAN with `onboot => false`. With
#   `ensure => absent`, the VLAN is stopped with `service netif stop` and
#   destroyed before its variables are removed.
# @param target
#   The rc.conf(5) style file that contains the variables.
#
# @example A VLAN on a lagg
#   fbsd::vlan { 'vlan10':
#     vlan_id   => 10,
#     vlandev   => 'lagg0',
#     ipaddress => '192.0.2.10',
#     netmask   => 24,
#   }
#
define fbsd::vlan (
  Integer[1, 4094]                                       $vlan_id,
  String[1]                                              $vlandev,
  Enum['present', 'absent']                              $ensure    = 'present',
  Optional[Integer[0, 7]]                                $pcp       = undef,
  Enum['static', 'dhcp', 'manual']                       $method    = 'static',
  Enum['inet', 'inet6']                                  $family    = 'inet',
  Optional[String[1]]                                    $ipaddress = undef,
  Optional[Variant[Integer[0, 128], Pattern[/\A\d+\z/]]] $netmask   = undef,
  Optional[Integer[42, 65536]]                           $mtu       = undef,
  Array[String[1]]                                       $options   = [],
  Boolean                                                $onboot    = true,
  Boolean                                                $apply     = true,
  Stdlib::Absolutepath                                   $target    = '/etc/rc.conf',
) {
  # rc.d/netif names a numeric vlans_<parent> entry <parent>.<tag>.
  if $name =~ /\A[0-9]+\z/ {
    fail("fbsd::vlan: '${name}' must not be numeric")
  }

  $var = regsubst($name, '[./+-]', '_', 'G')
  $parent_var = regsubst($vlandev, '[./+-]', '_', 'G')
  $create_args = $pcp ? {
    undef   => "vlan ${vlan_id}",
    default => "vlan ${vlan_id} vlanpcp ${pcp}",
  }
  $child = "vlans_${parent_var}+${name}@${target}"
  $create = "create_args_${var}@${target}"
  $ifconfig = "ifconfig_${var}@${target}"

  fbsd_sysrc { $child:
    ensure => $ensure,
  }

  if $ensure == 'absent' {
    fbsd_sysrc { [$create, $ifconfig]:
      ensure => absent,
    }
  } else {
    fbsd_sysrc { $create:
      value => $create_args,
    }

    fbsd_sysrc { $ifconfig:
      value => fbsd::interface_tokens([], $method, $family, $ipaddress, $netmask, $mtu, $options, $onboot),
    }
  }

  if $apply {
    $variables = Fbsd_sysrc[$child, $create, $ifconfig]

    if $ensure == 'absent' {
      include fbsd::routing

      # Stops the VLAN while its configuration still exists.
      exec { "fbsd netif stop ${name}":
        command => "/usr/sbin/service netif stop ${name}",
        onlyif  => "/usr/sbin/sysrc -c -f ${target} ifconfig_${var}",
        before  => $variables,
      }

      exec { "fbsd vlan destroy ${name}":
        command => "/sbin/ifconfig ${name} destroy",
        onlyif  => "/sbin/ifconfig ${name}",
        require => Exec["fbsd netif stop ${name}"],
        before  => $variables,
      }
      $variables ~> Exec['fbsd routing restart']
    } elsif $onboot {
      include fbsd::routing

      # A vlan<N> name is created directly, any other name is created as vlan and
      # renamed afterwards.
      $create_cmd = $name ? {
        /\Avlan[0-9]+\z/ => "/sbin/ifconfig ${name} create vlandev ${vlandev} ${create_args} up",
        default          => "i=\$(/sbin/ifconfig vlan create vlandev ${vlandev} ${create_args}) && /sbin/ifconfig \"\$i\" name ${name} && /sbin/ifconfig ${name} up",
      }

      exec { "fbsd vlan recreate ${name}":
        command     => "/sbin/ifconfig ${name} > /dev/null 2>&1 && /sbin/ifconfig ${name} destroy; ${create_cmd} && /usr/sbin/service netif start ${name}",
        provider    => 'shell',
        refreshonly => true,
        notify      => Exec["fbsd netif restart ${name}"],
      }
      Fbsd_sysrc[$child, $create] ~> Exec["fbsd vlan recreate ${name}"]
      Fbsd_sysrc[$ifconfig] -> Exec["fbsd vlan recreate ${name}"]

      exec { "fbsd netif restart ${name}":
        command     => "/usr/sbin/service netif restart ${name}",
        refreshonly => true,
        tag         => 'fbsd_netif_clone',
        notify      => Exec['fbsd routing restart'],
      }
      Fbsd_sysrc[$ifconfig] ~> Exec["fbsd netif restart ${name}"]

      # Restarting a cloned parent recreates the VLAN. The VLAN's restart exec runs
      # afterwards and triggers the restart of bridges that use the VLAN.
      Exec <| title == "fbsd netif restart ${vlandev}" and tag == 'fbsd_netif_clone' |> ~> Exec["fbsd netif restart ${name}"]
    }
  }
}
