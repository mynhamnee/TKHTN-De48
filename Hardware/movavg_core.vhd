library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity movavg_core is
    port (
        clk          : in  std_logic;
        resetn       : in  std_logic;
        clear        : in  std_logic;
        mode16       : in  std_logic;
        sample_valid : in  std_logic;
        sample_in    : in  signed(15 downto 0);
        average_out  : out signed(15 downto 0);
        sample_count : out unsigned(4 downto 0)
    );
end entity;

architecture rtl of movavg_core is
    type sample_array is array (0 to 15) of signed(15 downto 0);
    signal history : sample_array;
    signal wr_index : natural range 0 to 15;
    signal count : natural range 0 to 16;
    signal sum : signed(19 downto 0);
    signal average : signed(15 downto 0);
    signal active_mode : std_logic;
begin
    average_out <= average;
    sample_count <= to_unsigned(count, sample_count'length);

    process (clk)
        variable window_size : natural range 8 to 16;
        variable shift_bits : natural range 3 to 4;
        variable next_sum : signed(sum'range);
    begin
        if rising_edge(clk) then
            if resetn = '0' then
                active_mode <= '0';
                wr_index <= 0;
                count <= 0;
                sum <= (others => '0');
                average <= (others => '0');
            elsif clear = '1' or mode16 /= active_mode then
                -- The count masks all old buffer entries until the new window fills.
                active_mode <= mode16;
                wr_index <= 0;
                count <= 0;
                sum <= (others => '0');
                average <= (others => '0');
            elsif sample_valid = '1' then
                if active_mode = '1' then
                    window_size := 16;
                    shift_bits := 4;
                else
                    window_size := 8;
                    shift_bits := 3;
                end if;

                next_sum := sum;
                if count = window_size then
                    next_sum := next_sum - resize(history(wr_index), sum'length);
                else
                    count <= count + 1;
                end if;
                next_sum := next_sum + resize(sample_in, sum'length);
                sum <= next_sum;
                history(wr_index) <= sample_in;

                if wr_index = window_size - 1 then
                    wr_index <= 0;
                else
                    wr_index <= wr_index + 1;
                end if;

                if count >= window_size - 1 then
                    average <= resize(shift_right(next_sum, shift_bits), average'length);
                end if;
            end if;
        end if;
    end process;
end architecture;
