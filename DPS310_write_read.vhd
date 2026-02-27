library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity DPS310_SPI_WRITE is
  Port (
    start_conv : in  std_logic;
    data_rdy   : out std_logic;
    reg_TO_WRITE   : in std_logic_vector(7 downto 0);
    DATA_TO_WRITE  : in std_logic_vector(7 downto 0);
    clk_1M     : in  std_logic;
    SCLK       : out std_logic;
    MOSI       : out std_logic;
    MISO       : in  std_logic;
    CS         : out std_logic
  );
end DPS310_SPI_WRITE;



architecture Behavioral of DPS310_SPI_WRITE is

signal cs_signal    : std_logic := '1';
signal data_ready   : std_logic := '0';
signal count        : integer := 0;
signal cmd_byte     : std_logic_vector(7 downto 0) ;------------ reg_addr_write
signal instr        : std_logic_vector(7 downto 0) ;------------ data
signal data8        : std_logic_vector(7 downto 0) ;
signal data_count   : integer:=0;
signal sclk_enable  : std_logic := '0';
signal SCLK_signal  : std_logic;
signal data_en      : std_logic; 

begin
cmd_byte <= reg_TO_WRITE;
instr <= DATA_TO_WRITE;
-----------------------------------------------------------------
-- SCLK output with dead-time control
-----------------------------------------------------------------
SCLK_signal <= not clk_1M when sclk_enable = '1' else '0';
SCLK <= SCLK_signal;
process(clk_1M)
begin
  if rising_edge(clk_1M) then
    if start_conv = '1' then
      cs_signal <= '0';
      -----------------------------------------------------------------
      -- COMMAND PHASE  (count 0 → 7)
      -----------------------------------------------------------------
      if count <= 7 then
        sclk_enable <= '1';  -- clock ON
        MOSI <= cmd_byte(7 - count);
      -----------------------------------------------------------------
      -- DEAD TIME PHASE (count 8 → 15) : NO CLOCK
      -----------------------------------------------------------------
--      elsif count <= 15 then
--        sclk_enable <= '0';  -- clock OFF
--        MOSI <= '0';
--        data_count <= 0;
      -----------------------------------------------------------------
      -- READ PHASE (count 16 → 23)
      -----------------------------------------------------------------
      elsif count <= 15 and count >=8 then
        sclk_enable <= '1';  -- clock ON
--        MOSI <= '0';         -- dummy
        MOSI <= instr(15 - count);
      end if;
      count <= count + 1;
      -----------------------------------------------------------------
      -- STOP AFTER 24 CLOCKS + DEAD TIME
      -----------------------------------------------------------------
      if count = 16 then
        cs_signal  <= '1';
        data_ready <= '1';
        count      <= 0;
        data_en <= '0';
        sclk_enable <= '0'; 
      end if;
    else
      -- reset
      cs_signal   <= '1';
      MOSI        <= '0';
      sclk_enable <= '0';
      data_ready  <= '0';
      count       <= 0;
    end if;
  end if;
end process;


--data_process: process(sclk_signal)
--begin
--    if rising_edge(sclk_signal) then
--        if count <= 16 and count >=9 then
--            data8(16 - count) <= MISO;  -- maps to data8(7..0)
--        end if;
--    end if;
--end process;



data_rdy <= data_ready;
--data_reg <= data8;
CS <= cs_signal;

end Behavioral;
