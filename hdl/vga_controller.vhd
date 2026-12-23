LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.NUMERIC_STD.ALL;

ENTITY vga_controller IS
    PORT (
        clk                : IN  STD_LOGIC;
        DAC_CLK            : OUT STD_LOGIC;

        SW0, SW1, SW2, SW3 : IN STD_LOGIC;

        H, V               : OUT STD_LOGIC;

        Rout, Gout, Bout   : OUT STD_LOGIC_VECTOR(7 DOWNTO 0)
    );
END vga_controller;

ARCHITECTURE Behavior OF vga_controller IS

    -- Horizontal timing
    CONSTANT HP  : INTEGER := 96;
    CONSTANT HBP : INTEGER := 48;
    CONSTANT HA  : INTEGER := 640;
    CONSTANT HFP : INTEGER := 16;

    -- Vertical timing
    CONSTANT VP  : INTEGER := 2;
    CONSTANT VBP : INTEGER := 33;
    CONSTANT VA  : INTEGER := 480;
    CONSTANT VFP : INTEGER := 10;

    -- Static frame dimensions
    CONSTANT border_from_edge : INTEGER := 20;
    CONSTANT border_width     : INTEGER := 30;
    
    -- Goal openings: 180 pixels tall, centered at y=240.
    CONSTANT goal_top          : INTEGER := 150;
    CONSTANT goal_bottom       : INTEGER := 330;

    CONSTANT mid_line_width      : INTEGER := 318;
    CONSTANT mid_line_length     : INTEGER := 64;
    CONSTANT mid_line_length_half : INTEGER := mid_line_length / 2;

    CONSTANT reset_wait : INTEGER := 320;
    CONSTANT lost_wait  : INTEGER := 320;

    CONSTANT player_length     : INTEGER := 20;
    CONSTANT player_width      : INTEGER := 5;
    CONSTANT player_x_frm_goal : INTEGER := 10;

    CONSTANT ball_size : INTEGER := 4;

    CONSTANT mechanics_rate : INTEGER := 150000;

    -- Display signals
    SIGNAL hactive, vactive : STD_LOGIC := '0';
    SIGNAL hsync, vsync     : STD_LOGIC := '0';
    SIGNAL video_active     : STD_LOGIC := '0';

    SIGNAL xcnt, ycnt : INTEGER := 1;

    SIGNAL pxl_clk : STD_LOGIC := '0';

    SIGNAL r, g, b : STD_LOGIC := '0';

    -- Game FSM
    SIGNAL state         : INTEGER := 0;
    SIGNAL reset_counter : INTEGER := 0;
    SIGNAL lost_counter  : INTEGER := 0;

    SIGNAL mechanics_counter : INTEGER := 0;
    SIGNAL mechanics_signal  : STD_LOGIC := '1';

    -- Player coordinates
    SIGNAL p1, p2 : INTEGER := 240;

    -- Ball coordinates and directions
    SIGNAL ball_x, ball_y : INTEGER := 0;

    SIGNAL direction_x, direction_y : STD_LOGIC := '0';

    -- 0 = yellow
    -- 1 = red
    SIGNAL ball_color : INTEGER := 0;

    SIGNAL random : INTEGER := 0;

    --------------------------------------------------------------------------
    -- ChipScope ICON and ILA signals
    -- ILA DATA width = 29 bits; TRIG0 width = 1 bit.
    --------------------------------------------------------------------------

    SIGNAL CONTROL0    : STD_LOGIC_VECTOR(35 DOWNTO 0);
    SIGNAL ila_data    : STD_LOGIC_VECTOR(28 DOWNTO 0);
    SIGNAL ila_trigger : STD_LOGIC_VECTOR(0 DOWNTO 0);

    SIGNAL xcnt_probe  : STD_LOGIC_VECTOR(9 DOWNTO 0);
    SIGNAL ycnt_probe  : STD_LOGIC_VECTOR(9 DOWNTO 0);

    -- Component declarations must match the generated ChipScope cores.
    COMPONENT ICON
        PORT (
            CONTROL0 : INOUT STD_LOGIC_VECTOR(35 DOWNTO 0)
        );
    END COMPONENT;

    COMPONENT ILA
        PORT (
            CONTROL : INOUT STD_LOGIC_VECTOR(35 DOWNTO 0);
            CLK     : IN STD_LOGIC;
            DATA    : IN STD_LOGIC_VECTOR(28 DOWNTO 0);
            TRIG0   : IN STD_LOGIC_VECTOR(0 DOWNTO 0)
        );
    END COMPONENT;

BEGIN

    --------------------------------------------------------------------------
    -- ChipScope signal probes
    --------------------------------------------------------------------------

    -- Convert horizontal and vertical counters to 10-bit vectors.
    xcnt_probe <= STD_LOGIC_VECTOR(TO_UNSIGNED(xcnt, 10));
    ycnt_probe <= STD_LOGIC_VECTOR(TO_UNSIGNED(ycnt, 10));

    -- Probe bit layout:
    -- [28]    pixel clock
    -- [27:18] horizontal counter
    -- [17:8]  vertical counter
    -- [7]     horizontal sync
    -- [6]     vertical sync
    -- [5]     horizontal active
    -- [4]     vertical active
    -- [3]     video active
    -- [2]     red
    -- [1]     green
    -- [0]     blue
    ila_data <= pxl_clk & xcnt_probe & ycnt_probe &
                hsync & vsync & hactive & vactive & video_active & r & g & b;

    -- Trigger when vertical sync is asserted (active low).
    ila_trigger(0) <= NOT vsync;

    --------------------------------------------------------------------------
    -- ChipScope ICON instance
    --------------------------------------------------------------------------

    icon_inst : ICON
        PORT MAP (
            CONTROL0 => CONTROL0
        );

    --------------------------------------------------------------------------
    -- ChipScope ILA instance
    --------------------------------------------------------------------------

    ila_inst : ILA
        PORT MAP (
            CONTROL => CONTROL0,
            CLK     => clk,
            DATA    => ila_data,
            TRIG0   => ila_trigger
        );

    --------------------------------------------------------------------------
    -- Clock divider
    --------------------------------------------------------------------------

    PROCESS(clk)
    BEGIN
        IF (clk'EVENT AND clk = '1') THEN
            pxl_clk <= NOT pxl_clk;
        END IF;
    END PROCESS;

    --------------------------------------------------------------------------
    -- VGA horizontal synchronization
    --------------------------------------------------------------------------

    PROCESS(pxl_clk)
    BEGIN
        IF (pxl_clk'EVENT AND pxl_clk = '1') THEN

            xcnt <= xcnt + 1;

            IF (xcnt > (HA + HBP + HFP + HP - 1)) THEN
                xcnt <= 0;
            END IF;

            IF (xcnt < HP) THEN
                hsync <= '0';
            ELSE
                hsync <= '1';
            END IF;

            IF ((xcnt > (HP + HBP - 1)) AND
                (xcnt < (HP + HBP + HA))) THEN
                hactive <= '1';
            ELSE
                hactive <= '0';
            END IF;

        END IF;
    END PROCESS;

    --------------------------------------------------------------------------
    -- VGA vertical synchronization
    --------------------------------------------------------------------------

    PROCESS(hsync)
    BEGIN
        IF (hsync'EVENT AND hsync = '0') THEN

            ycnt <= ycnt + 1;

            IF (ycnt > (VA + VBP + VFP + VP - 1)) THEN
                ycnt <= 0;
            END IF;

            IF (ycnt < VP) THEN
                vsync <= '0';
            ELSE
                vsync <= '1';
            END IF;

            IF ((ycnt > (VP + VBP)) AND
                (ycnt < (VP + VBP + VA - 1))) THEN
                vactive <= '1';
            ELSE
                vactive <= '0';
            END IF;

        END IF;
    END PROCESS;

    video_active <= hactive AND vactive;

    --------------------------------------------------------------------------
    -- Mechanics update signal
    --------------------------------------------------------------------------

    PROCESS(pxl_clk)
    BEGIN
        IF (pxl_clk'EVENT AND pxl_clk = '1') THEN

            mechanics_counter <= mechanics_counter + 1;

            IF (mechanics_counter = mechanics_rate) THEN
                mechanics_signal <= '1';
                mechanics_counter <= 0;
            ELSE
                mechanics_signal <= '0';
            END IF;

        END IF;
    END PROCESS;

    --------------------------------------------------------------------------
    -- Game mechanics
    --------------------------------------------------------------------------

    PROCESS(mechanics_signal, SW0, SW1, SW2, SW3)
    BEGIN

        IF (mechanics_signal'EVENT AND mechanics_signal = '1') THEN

            random <= random + 1;

            IF (random = 4) THEN
                random <= 0;
            END IF;

            ------------------------------------------------------------------
            -- Reset state
            ------------------------------------------------------------------

            IF (state = 0) THEN

                reset_counter <= reset_counter + 1;

                IF (reset_counter = reset_wait) THEN

                    state <= 1;
                    reset_counter <= 0;

                    p1 <= 240;
                    p2 <= 240;

                    ball_x <= 320;
                    ball_y <= 240;

                    ball_color <= 0;

                    IF (random = 0) THEN
                        direction_x <= '1';
                        direction_y <= '0';

                    ELSIF (random = 1) THEN
                        direction_x <= '0';
                        direction_y <= '0';

                    ELSIF (random = 2) THEN
                        direction_x <= '0';
                        direction_y <= '1';

                    ELSE
                        direction_x <= '1';
                        direction_y <= '1';

                    END IF;

                END IF;

            ------------------------------------------------------------------
            -- Playing state
            ------------------------------------------------------------------

            ELSIF (state = 1) THEN

                -- Blue left paddle (Player 1): SW0 enables, SW1 sets direction.
                -- SW0 = 0: stopped. SW0 = 1: moving.
                -- SW1 = 1: up. SW1 = 0: down.
                IF (SW1 = '1') THEN
                    IF (SW0 = '1') THEN
                        p1 <= p1 - 1;
                    ELSE
                        p1 <= p1 + 1;
                    END IF;
                END IF;

                -- Pink right paddle (Player 2): SW2 enables, SW3 sets direction.
                -- SW2 = 0: stopped. SW2 = 1: moving.
                -- SW3 = 1: up. SW3 = 0: down.
                IF (SW2 = '1') THEN
                    IF (SW3 = '1') THEN
                        p2 <= p2 - 1;
                    ELSE
                        p2 <= p2 + 1;
                    END IF;
                END IF;

                -- Paddle movement boundaries
                IF (p1 < (border_width + player_length + 1)) THEN
                    p1 <= border_width + player_length + 1;
                END IF;

                IF (p2 < (border_width + player_length + 1)) THEN
                    p2 <= border_width + player_length + 1;
                END IF;

                IF (p1 > (VA - (border_width + player_length + 1))) THEN
                    p1 <= VA - (border_width + player_length + 1);
                END IF;

                IF (p2 > (VA - (border_width + player_length + 1))) THEN
                    p2 <= VA - (border_width + player_length + 1);
                END IF;

                ------------------------------------------------------------------
                -- Ball movement
                ------------------------------------------------------------------

                IF (direction_x = '0') THEN
                    ball_x <= ball_x - 1;
                ELSE
                    ball_x <= ball_x + 1;
                END IF;

                IF (direction_y = '0') THEN
                    ball_y <= ball_y - 1;
                ELSE
                    ball_y <= ball_y + 1;
                END IF;

                ------------------------------------------------------------------
                -- Goal conditions
                -- Ball turns red only after its entire body passes the line.
                ------------------------------------------------------------------

                IF (((ball_y - ball_size) > goal_top) AND
                    ((ball_y + ball_size) < goal_bottom)) THEN

                    -- Left goal
                    IF ((ball_x + ball_size) < border_from_edge) THEN
                        state <= 2;
                        ball_color <= 1;

                    -- Right goal
                    ELSIF ((ball_x - ball_size) >
                           (HA - border_from_edge)) THEN
                        state <= 2;
                        ball_color <= 1;

                    END IF;

                END IF;

                ------------------------------------------------------------------
                -- Outer border collisions
                ------------------------------------------------------------------

                -- Right wall
                IF (ball_x > (HA - border_width - ball_size - 1)) AND NOT
                   (((ball_y + ball_size) >= goal_top) AND
                    ((ball_y - ball_size) <= goal_bottom)) THEN

                    direction_x <= '0';

                END IF;

                -- Bottom wall
                IF (ball_y > (VA - border_width - ball_size - 1)) THEN
                    direction_y <= '0';
                END IF;

                -- Left wall
                IF (ball_x < (border_width + ball_size + 1)) AND NOT
                   (((ball_y + ball_size) >= goal_top) AND
                    ((ball_y - ball_size) <= goal_bottom)) THEN

                    direction_x <= '1';

                END IF;

                -- Top wall
                IF (ball_y < (border_width + ball_size + 1)) THEN
                    direction_y <= '1';
                END IF;

                ------------------------------------------------------------------
                -- Paddle collisions
                -- Detects contact with the paddle from either horizontal side.
                ------------------------------------------------------------------

                -- Player 1 paddle
                IF (((ball_y + ball_size) >= (p1 - player_length)) AND
                    ((ball_y - ball_size) <= (p1 + player_length))) THEN

                    -- Ball approaching P1 while moving left
                    IF ((direction_x = '0') AND
                        ((ball_x - ball_size) <=
                         (border_width + player_x_frm_goal + player_width)) AND
                        ((ball_x + ball_size) >=
                         (border_width + player_x_frm_goal))) THEN

                        direction_x <= '1';

                    END IF;

                END IF;

                -- Player 2 paddle
                IF (((ball_y + ball_size) >= (p2 - player_length)) AND
                    ((ball_y - ball_size) <= (p2 + player_length))) THEN

                    -- Ball approaching P2 while moving right
                    IF ((direction_x = '1') AND
                        ((ball_x + ball_size) >=
                         (HA - border_width - player_x_frm_goal - player_width)) AND
                        ((ball_x - ball_size) <=
                         (HA - border_width - player_x_frm_goal))) THEN

                        direction_x <= '0';

                    END IF;

                END IF;

            ------------------------------------------------------------------
            -- Lost state
            ------------------------------------------------------------------

            ELSE

                lost_counter <= lost_counter + 1;

                IF (direction_x = '0') THEN
                    ball_x <= ball_x - 1;
                ELSE
                    ball_x <= ball_x + 1;
                END IF;

                IF (direction_y = '0') THEN
                    ball_y <= ball_y - 1;
                ELSE
                    ball_y <= ball_y + 1;
                END IF;

                IF (lost_counter = lost_wait) THEN

                    state <= 0;
                    lost_counter <= 0;

                    p1 <= 240;
                    p2 <= 240;

                    ball_x <= 320;
                    ball_y <= 240;

                    ball_color <= 0;

                END IF;

            END IF;

        END IF;

    END PROCESS;

    --------------------------------------------------------------------------
    -- Game display
    --------------------------------------------------------------------------

    PROCESS(pxl_clk, video_active, xcnt, ycnt, p1, p2, ball_x, ball_y, ball_color)
    BEGIN

        IF (video_active = '1') THEN

            -- Default green background
            r <= '0';
            g <= '1';
            b <= '0';

            ------------------------------------------------------------------
            -- Static borders
            ------------------------------------------------------------------

            IF ((ycnt >= (VP + VBP + border_from_edge)) AND
                (ycnt < (VP + VBP + VA - border_from_edge))) THEN

                -- Horizontal top and bottom borders
                IF (((ycnt >= (VP + VBP + border_from_edge)) AND
                     (ycnt < (VP + VBP + border_width))) OR

                    ((ycnt >= (VP + VBP + VA - border_width)) AND
                     (ycnt < (VP + VBP + VA - border_from_edge)))) THEN

                    IF ((xcnt > (HP + HBP + border_from_edge - 1)) AND
                        (xcnt < (HP + HBP + HA - border_from_edge))) THEN

                        r <= '1';
                        g <= '1';
                        b <= '1';

                    END IF;

                ELSE

                    IF ((xcnt > (HP + HBP + border_from_edge - 1)) AND
                        (xcnt < (HP + HBP + HA - border_from_edge))) THEN

                        -- Left and right vertical borders
                        IF (((xcnt >= (HP + HBP + border_from_edge)) AND
                             (xcnt < (HP + HBP + border_width))) OR

                            ((xcnt >= (HP + HBP + HA - border_width)) AND
                             (xcnt < (HP + HBP + HA - border_from_edge)))) THEN

                            -- Leave the goal opening
                            IF ((ycnt < (VP + VBP + goal_top)) OR
                                (ycnt >= (VP + VBP + goal_bottom))) THEN

                                r <= '1';
                                g <= '1';
                                b <= '1';

                            END IF;

                        ELSE

                            -- Centre dashed line
                            IF ((xcnt > (HP + HBP + mid_line_width - 1)) AND
                                (xcnt < (HP + HBP + HA - mid_line_width))) THEN

                                IF ((ycnt rem mid_line_length) <
                                    mid_line_length_half) THEN

                                    r <= '0';
                                    g <= '0';
                                    b <= '0';

                                END IF;

                            END IF;

                        END IF;

                    END IF;

                END IF;

            END IF;

            ------------------------------------------------------------------
            -- Player 1: blue
            ------------------------------------------------------------------

            IF ((xcnt > (HP + HBP + border_width +
                         player_x_frm_goal - 1)) AND

                (xcnt < (HP + HBP + border_width +
                         player_x_frm_goal + player_width))) THEN

                IF ((ycnt < (VP + VBP + p1 + player_length)) AND
                    (ycnt > (VP + VBP + p1 - player_length - 1))) THEN

                    r <= '0';
                    g <= '0';
                    b <= '1';

                END IF;

            END IF;

            ------------------------------------------------------------------
            -- Player 2: pink
            ------------------------------------------------------------------

            IF ((xcnt > (HP + HBP + HA -
                         (border_width + player_x_frm_goal + player_width))) AND

                (xcnt < (HP + HBP + HA -
                         (border_width + player_x_frm_goal - 1)))) THEN

                IF ((ycnt < (VP + VBP + p2 + player_length)) AND
                    (ycnt > (VP + VBP + p2 - player_length - 1))) THEN

                    r <= '1';
                    g <= '0';
                    b <= '1';

                END IF;

            END IF;

            ------------------------------------------------------------------
            -- Ball
            ------------------------------------------------------------------

            IF ((xcnt > (HP + HBP + ball_x - ball_size - 1)) AND
                (xcnt < (HP + HBP + ball_x + ball_size))) THEN

                IF ((ycnt > (VP + VBP + ball_y - ball_size - 1)) AND
                    (ycnt < (VP + VBP + ball_y + ball_size))) THEN

                    IF (ball_color = 0) THEN

                        -- Yellow
                        r <= '1';
                        g <= '1';
                        b <= '0';

                    ELSIF (ball_color = 1) THEN

                        -- Red
                        r <= '1';
                        g <= '0';
                        b <= '0';

                    ELSE

                        r <= '0';
                        g <= '0';
                        b <= '1';

                    END IF;

                END IF;

            END IF;

        ELSE

            r <= '0';
            g <= '0';
            b <= '0';

        END IF;

    END PROCESS;

    --------------------------------------------------------------------------
    -- Output pins
    --------------------------------------------------------------------------

    DAC_CLK <= pxl_clk;

    H <= hsync;
    V <= vsync;

    Rout <= (OTHERS => r);
    Gout <= (OTHERS => g);
    Bout <= (OTHERS => b);

END Behavior;