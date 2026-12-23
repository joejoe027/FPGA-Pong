-- Empty stand-ins for the ChipScope cores, used in simulation only.
library ieee;
use ieee.std_logic_1164.all;
entity ICON is
    port (CONTROL0 : inout std_logic_vector(35 downto 0));
end ICON;
architecture stub of ICON is begin end stub;

library ieee;
use ieee.std_logic_1164.all;
entity ILA is
    port (CONTROL : inout std_logic_vector(35 downto 0);
          CLK     : in std_logic;
          DATA    : in std_logic_vector(28 downto 0);
          TRIG0   : in std_logic_vector(0 downto 0));
end ILA;
architecture stub of ILA is begin end stub;
