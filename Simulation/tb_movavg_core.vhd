library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_movavg_core is
end entity;

architecture sim of tb_movavg_core is
    signal clk : std_logic := '0';
    signal resetn, clear, mode16, sample_valid : std_logic := '0';
    signal sample_in : signed(15 downto 0) := (others => '0');
    signal average_out : signed(15 downto 0);
    signal sample_count : unsigned(4 downto 0);
    signal done : boolean := false;
begin
    clk <= not clk after 5 ns when not done else '0';

    dut : entity work.movavg_core
        port map (clk, resetn, clear, mode16, sample_valid,
                  sample_in, average_out, sample_count);

    stimulus : process
        procedure check(expected_count, expected_avg : integer) is
        begin
            assert to_integer(sample_count) = expected_count
                report "Wrong count: got " & integer'image(to_integer(sample_count)) &
                       ", expected " & integer'image(expected_count) severity failure;
            assert to_integer(average_out) = expected_avg
                report "Wrong average: got " & integer'image(to_integer(average_out)) &
                       ", expected " & integer'image(expected_avg) severity failure;
        end procedure;

        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure push(sample_value, expected_count, expected_avg : integer) is
        begin
            sample_in <= to_signed(sample_value, sample_in'length);
            sample_valid <= '1';
            tick;
            check(expected_count, expected_avg);
            sample_valid <= '0';
        end procedure;
    begin
        tick;
        check(0, 0);
        resetn <= '1';

        for i in 1 to 7 loop
            push(10 * i, i, 0);
        end loop;
        push(80, 8, 45);
        tick;
        check(8, 45);
        for i in 9 to 24 loop
            push(10 * i, 8, 10 * i - 35);
        end loop;
        report "PASS: N=8, blank cycles and buffer wraparound";

        mode16 <= '1';
        tick;
        check(0, 0);
        for i in 1 to 15 loop
            push(10 * i, i, 0);
        end loop;
        push(160, 16, 85);
        push(170, 16, 95);
        report "PASS: N=16, mode change clears the old window";

        clear <= '1';
        tick;
        check(0, 0);
        clear <= '0';
        for i in 1 to 15 loop
            push(-32768, i, 0);
        end loop;
        push(-32768, 16, -32768);
        push(32767, 16, -28673);
        report "PASS: signed extremes and negative rounding";

        clear <= '1';
        tick;
        check(0, 0);
        clear <= '0';
        for i in 1 to 15 loop
            push(32767, i, 0);
        end loop;
        push(32767, 16, 32767);
        push(-32768, 16, 28671);
        report "PASS: positive full-scale sum";

        mode16 <= '0';
        tick;
        check(0, 0);
        for i in 1 to 7 loop
            push(0, i, 0);
        end loop;
        push(-1, 8, -1);
        resetn <= '0';
        tick;
        check(0, 0);
        report "PASS: ALL MOVAVG CORE TESTS";
        done <= true;
        wait;
    end process;
end architecture;
