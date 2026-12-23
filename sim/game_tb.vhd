-- Checks the game logic: serve, paddle control, bounces, scoring and restart.
-- run.sh builds this against a copy of the design with a much smaller
-- mechanics_rate so the ball moves fast enough to simulate.
library ieee;
use ieee.std_logic_1164.all;
use std.env.all;

entity game_tb is end game_tb;

architecture sim of game_tb is
    signal clk : std_logic := '0';
    signal sw0, sw1, sw2, sw3 : std_logic := '0';
begin
    clk <= not clk after 10 ns;

    dut : entity work.vga_controller port map (
        clk => clk, DAC_CLK => open, SW0 => sw0, SW1 => sw1, SW2 => sw2,
        SW3 => sw3, H => open, V => open, Rout => open, Gout => open,
        Bout => open);

    test : process
        alias tick   is << signal .game_tb.dut.mechanics_signal : std_logic >>;
        alias state  is << signal .game_tb.dut.state : integer >>;
        alias p1     is << signal .game_tb.dut.p1 : integer >>;
        alias p2     is << signal .game_tb.dut.p2 : integer >>;
        alias ball_x is << signal .game_tb.dut.ball_x : integer >>;
        alias ball_y is << signal .game_tb.dut.ball_y : integer >>;
        alias colour is << signal .game_tb.dut.ball_color : integer >>;
        alias dir_x  is << signal .game_tb.dut.direction_x : std_logic >>;
        alias dir_y  is << signal .game_tb.dut.direction_y : std_logic >>;

        variable failures : natural := 0;
        variable left_hits, right_hits, top_hits, bottom_hits, n : natural := 0;
        variable old_x, old_y : std_logic;
        variable inside : boolean := true;

        procedure check(ok : boolean; name : string) is
        begin
            if ok then report "pass: " & name;
            else
                report "FAIL: " & name severity error;
                failures := failures + 1;
            end if;
        end procedure;

        -- Wait for one game update and let the signals settle.
        procedure step(count : positive := 1) is
        begin
            for i in 1 to count loop
                wait until rising_edge(tick);
                wait for 1 ns;
            end loop;
        end procedure;

        -- Set both paddles: enable '0' holds still, up '1' moves up.
        procedure paddles(en1, up1, en2, up2 : std_logic) is
        begin
            sw1 <= en1; sw0 <= up1; sw2 <= en2; sw3 <= up2;
        end procedure;
    begin
        while state /= 1 loop step; end loop;
        check(ball_x = 320 and ball_y = 240 and colour = 0,
              "serve starts with a yellow ball in the centre");
        check(p1 = 240 and p2 = 240, "paddles start in the middle");

        paddles('1', '1', '1', '0'); step(40);
        check(p1 = 200 and p2 = 280, "switches move each paddle up or down");
        paddles('0', '1', '0', '0'); step(10);
        check(p1 = 200 and p2 = 280, "paddles hold still when disabled");
        paddles('1', '1', '1', '0'); step(250);
        check(p1 >= 50 and p1 <= 51 and p2 >= 429 and p2 <= 430,
              "paddles stop at the borders");

        -- Make both paddles follow the ball and count the bounces.
        for i in 1 to 6000 loop
            old_x := dir_x; old_y := dir_y;
            paddles('1', '0', '1', '0');
            if p1 > ball_y then sw0 <= '1'; end if;
            if p2 > ball_y then sw3 <= '1'; end if;
            step;
            if state = 1 then
                if old_x = '0' and dir_x = '1' and ball_x < 60 then
                    left_hits := left_hits + 1;
                end if;
                if old_x = '1' and dir_x = '0' and ball_x > 580 then
                    right_hits := right_hits + 1;
                end if;
                if old_y = '0' and dir_y = '1' then top_hits := top_hits + 1; end if;
                if old_y = '1' and dir_y = '0' then bottom_hits := bottom_hits + 1; end if;
                inside := inside and ball_x > 30 and ball_x < 610
                                 and ball_y > 30 and ball_y < 450;
            end if;
        end loop;
        check(left_hits > 0, "ball bounces off the left paddle");
        check(right_hits > 0, "ball bounces off the right paddle");
        check(top_hits > 0 and bottom_hits > 0, "ball bounces off top and bottom");
        check(inside and state = 1, "ball stays in the field while paddles follow it");

        -- Move the paddles out of the way until someone scores.
        paddles('1', '1', '1', '1');
        while state /= 2 and n < 20000 loop step; n := n + 1; end loop;
        check(state = 2 and colour = 1, "ball turns red after passing a gate");
        check((ball_x < 20 or ball_x > 620) and ball_y > 150 and ball_y < 330,
              "goal only counts through the opening");

        n := 0;
        while state = 2 and n < 1000 loop step; n := n + 1; end loop;
        check(state = 0 and colour = 0 and ball_x = 320 and ball_y = 240,
              "ball returns to the centre in yellow");
        n := 0;
        while state /= 1 and n < 1000 loop step; n := n + 1; end loop;
        check(state = 1, "a new serve starts");

        if failures = 0 then report "ALL CHECKS PASSED";
        else report integer'image(failures) & " CHECK(S) FAILED"; end if;
        stop(boolean'pos(failures > 0));
    end process;
end sim;
