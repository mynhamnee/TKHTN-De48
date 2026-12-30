library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity movavg_ip_v1_0_S_AXI is
    generic (
        C_S_AXI_DATA_WIDTH : integer := 32;
        C_S_AXI_ADDR_WIDTH : integer := 4
    );
    port (
        S_AXI_ACLK    : in  std_logic;
        S_AXI_ARESETN : in  std_logic;
        S_AXI_AWADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
        S_AXI_AWPROT  : in  std_logic_vector(2 downto 0);
        S_AXI_AWVALID : in  std_logic;
        S_AXI_AWREADY : out std_logic;
        S_AXI_WDATA   : in  std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
        S_AXI_WSTRB   : in  std_logic_vector(C_S_AXI_DATA_WIDTH/8-1 downto 0);
        S_AXI_WVALID  : in  std_logic;
        S_AXI_WREADY  : out std_logic;
        S_AXI_BRESP   : out std_logic_vector(1 downto 0);
        S_AXI_BVALID  : out std_logic;
        S_AXI_BREADY  : in  std_logic;
        S_AXI_ARADDR  : in  std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
        S_AXI_ARPROT  : in  std_logic_vector(2 downto 0);
        S_AXI_ARVALID : in  std_logic;
        S_AXI_ARREADY : out std_logic;
        S_AXI_RDATA   : out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
        S_AXI_RRESP   : out std_logic_vector(1 downto 0);
        S_AXI_RVALID  : out std_logic;
        S_AXI_RREADY  : in  std_logic
    );
end entity;

architecture rtl of movavg_ip_v1_0_S_AXI is
    constant CTRL   : std_logic_vector(3 downto 0) := x"0";
    constant SAMPLE : std_logic_vector(3 downto 0) := x"4";
    constant AVG    : std_logic_vector(3 downto 0) := x"8";
    constant STATUS : std_logic_vector(3 downto 0) := x"C";

    signal aw_pending, w_pending : std_logic;
    signal aw_ready, w_ready, ar_ready : std_logic;
    signal b_valid, r_valid : std_logic;
    signal aw_offset, ar_offset : std_logic_vector(3 downto 0);
    signal write_data : std_logic_vector(15 downto 0);
    signal low_strobes : std_logic_vector(1 downto 0);
    signal read_data : std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);

    signal mode16, core_mode16 : std_logic;
    signal write_commit, ctrl_write, clear, push : std_logic;
    signal average : signed(15 downto 0);
    signal count : unsigned(4 downto 0);
    signal full : std_logic;
begin
    assert C_S_AXI_DATA_WIDTH = 32 and C_S_AXI_ADDR_WIDTH >= 4
        report "movavg_ip requires a 32-bit AXI data bus and at least 4 address bits"
        severity failure;

    aw_ready <= S_AXI_ARESETN and not aw_pending and not b_valid;
    w_ready  <= S_AXI_ARESETN and not w_pending and not b_valid;
    ar_ready <= S_AXI_ARESETN and not r_valid;

    S_AXI_AWREADY <= aw_ready;
    S_AXI_WREADY  <= w_ready;
    S_AXI_ARREADY <= ar_ready;
    S_AXI_BVALID  <= b_valid;
    S_AXI_BRESP   <= "00";
    S_AXI_RVALID  <= r_valid;
    S_AXI_RRESP   <= "00";
    S_AXI_RDATA   <= read_data;

    ar_offset <= S_AXI_ARADDR(3 downto 0);

    -- Accept the address and data independently, then commit the write once.
    write_commit <= S_AXI_ARESETN and aw_pending and w_pending and not b_valid;
    ctrl_write <= write_commit and low_strobes(0) when aw_offset = CTRL else '0';
    core_mode16 <= write_data(0) when ctrl_write = '1' else mode16;
    clear <= ctrl_write and write_data(1);
    push <= write_commit when aw_offset = SAMPLE and low_strobes = "11" else '0';

    full <= '1' when (mode16 = '0' and count = to_unsigned(8, count'length)) or
                     (mode16 = '1' and count = to_unsigned(16, count'length)) else '0';

    filter_core : entity work.movavg_core
        port map (
            clk          => S_AXI_ACLK,
            resetn       => S_AXI_ARESETN,
            clear        => clear,
            mode16       => core_mode16,
            sample_valid => push,
            sample_in    => signed(write_data),
            average_out  => average,
            sample_count => count
        );

    process (S_AXI_ACLK)
    begin
        if rising_edge(S_AXI_ACLK) then
            if S_AXI_ARESETN = '0' then
                aw_pending <= '0';
                w_pending <= '0';
                b_valid <= '0';
                r_valid <= '0';
                aw_offset <= (others => '0');
                write_data <= (others => '0');
                low_strobes <= (others => '0');
                read_data <= (others => '0');
                mode16 <= '0';
            else
                if aw_ready = '1' and S_AXI_AWVALID = '1' then
                    aw_offset <= S_AXI_AWADDR(3 downto 0);
                    aw_pending <= '1';
                end if;

                if w_ready = '1' and S_AXI_WVALID = '1' then
                    write_data <= S_AXI_WDATA(15 downto 0);
                    low_strobes <= S_AXI_WSTRB(1 downto 0);
                    w_pending <= '1';
                end if;

                if write_commit = '1' then
                    aw_pending <= '0';
                    w_pending <= '0';
                    b_valid <= '1';
                elsif S_AXI_BREADY = '1' then
                    b_valid <= '0';
                end if;

                if ctrl_write = '1' then
                    mode16 <= write_data(0);
                end if;

                if ar_ready = '1' and S_AXI_ARVALID = '1' then
                    read_data <= (others => '0');

                    case ar_offset is
                        when CTRL =>
                            read_data(0) <= mode16;
                        when AVG =>
                            read_data <= std_logic_vector(resize(average, read_data'length));
                        when STATUS =>
                            read_data(0) <= full;
                            read_data(12 downto 8) <= std_logic_vector(count);
                        when others =>
                            null;
                    end case;

                    r_valid <= '1';
                elsif S_AXI_RREADY = '1' then
                    r_valid <= '0';
                end if;
            end if;
        end if;
    end process;
end architecture;