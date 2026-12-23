-- Checks the VGA timing and the picture using only the design's outputs,
-- against the standard 640x480 numbers (800 clocks per line, 525 lines).
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;

entity vga_tb is end vga_tb;

architecture sim of vga_tb is
    signal clk : std_logic := '0';
    signal sw  : std_logic := '0';
    signal pix, h, v : std_logic;
    signal r, g, b : std_logic_vector(7 downto 0);
begin
    clk <= not clk after 10 ns; -- 50 MHz

    dut : entity work.vga_controller port map (
        clk => clk, DAC_CLK => pix, SW0 => sw, SW1 => sw, SW2 => sw, SW3 => sw,
        H => h, V => v, Rout => r, Gout => g, Bout => b);

    test : process
        type frame_t is array (0 to 479, 0 to 639) of std_logic_vector(2 downto 0);
        variable screen : frame_t := (others => (others => "000"));
        variable failures : natural := 0;
        variable h_old, v_old : std_logic := '1';
        variable x, y : integer := 0;          -- clocks / lines since sync
        variable h_low, v_low : natural := 0;
        variable line_len, frame_len, sync_w, vsync_w : natural := 0;
        variable first_x, last_x : integer;
        variable active_w, active_lines, frames : natural := 0;
        variable lines_seen : natural := 0;
        variable t0 : time;

        procedure check(name : string; got, expected : integer) is
        begin
            if got = expected then
                report "pass: " & name & " = " & integer'image(got);
            else
                report "FAIL: " & name & " = " & integer'image(got) &
                       ", expected " & integer'image(expected) severity error;
                failures := failures + 1;
            end if;
        end procedure;

        procedure pixel(name : string; px, py : natural;
                        rgb : std_logic_vector(2 downto 0)) is
        begin
            if screen(py, px) = rgb then
                report "pass: " & name;
            else
                report "FAIL: " & name & " has the wrong colour" severity error;
                failures := failures + 1;
            end if;
        end procedure;
    begin
        wait until rising_edge(pix);
        t0 := now;
        wait until rising_edge(pix);
        check("pixel clock period (ns)", (now - t0) / 1 ns, 40);

        first_x := 9999; last_x := -1;
        -- The first serve happens after about 2 s, so capture the frames
        -- that follow it (ball at the centre, yellow).
        wait for 1950 ms;

        loop
            wait until falling_edge(pix);
            x := x + 1;
            if h = '0' then h_low := h_low + 1; end if;

            if h_old = '1' and h = '0' then     -- start of a new line
                line_len := x;
                x := 0;
                if last_x >= 0 then
                    active_w := last_x - first_x + 1;
                    lines_seen := lines_seen + 1;
                end if;
                first_x := 9999; last_x := -1;
                y := y + 1;
                if v = '0' then
                    v_low := v_low + 1;
                elsif v_old = '0' then
                    vsync_w := v_low;
                    v_low := 0;
                end if;
                if v_old = '1' and v = '0' then -- start of a new frame
                    frame_len := y;
                    active_lines := lines_seen;
                    y := 0; lines_seen := 0;
                    frames := frames + 1;
                    exit when frames = 3;
                end if;
                v_old := v;
            end if;

            if h_old = '0' and h = '1' then
                sync_w := h_low;
                h_low := 0;
            end if;
            h_old := h;

            if (r(7) or g(7) or b(7)) = '1' then
                if x < first_x then first_x := x; end if;
                if x > last_x then last_x := x; end if;
            end if;

            -- Store the visible picture (96 sync + 48 back porch clocks,
            -- 2 sync + 33 back porch lines).
            if x >= 144 and x < 784 and y >= 35 and y < 515 then
                screen(y - 35, x - 144) := r(7) & g(7) & b(7);
            end if;
        end loop;

        check("clocks per line", line_len, 800);
        check("horizontal sync width (clocks)", sync_w, 96);
        check("lines per frame", frame_len, 525);
        check("vertical sync width (lines)", vsync_w, 2);
        check("visible pixels per line", active_w, 640);
        check("visible lines per frame", active_lines, 480);

        pixel("green background", 150, 100, "010");
        pixel("white top border", 150, 25, "111");
        pixel("white bottom border", 150, 455, "111");
        pixel("white left border", 25, 100, "111");
        pixel("white right border", 615, 100, "111");
        pixel("left gate opening", 25, 240, "010");
        pixel("right gate opening", 615, 240, "010");
        pixel("blue paddle", 42, 240, "001");
        pixel("pink paddle", 598, 240, "101");

        if failures = 0 then report "ALL CHECKS PASSED";
        else report integer'image(failures) & " CHECK(S) FAILED"; end if;
        stop(boolean'pos(failures > 0));
    end process;
end sim;
