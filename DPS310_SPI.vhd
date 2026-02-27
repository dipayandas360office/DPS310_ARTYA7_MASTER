library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity DPS310_SPI_READ is
  Port (
    start_conv : in  std_logic;
    data_rdy   : out std_logic;
    data_reg   : out std_logic_vector(47 downto 0);
    reg_addr_read : in  std_logic_vector(7 downto 0);
    clk_1M     : in  std_logic;
    SCLK       : out std_logic;
    MOSI       : out std_logic;
    MISO       : in  std_logic;
    CS         : out std_logic
  );
end DPS310_SPI_READ;



architecture Behavioral of DPS310_SPI_READ is

signal cs_signal    : std_logic := '1';
signal data_ready   : std_logic := '0';
signal count        : integer := 0;
signal cmd_byte     : std_logic_vector(7 downto 0);
signal data24_T , data24_p       : std_logic_vector(23 downto 0) ;
signal data_count   : integer:=0;
signal sclk_enable  : std_logic := '0';
signal SCLK_signal  : std_logic;
signal data_en      : std_logic; 
signal cmd_byte_2 , cmd_byte_3 , cmd_byte_4 , cmd_byte_5 ,cmd_byte_6: std_logic_vector(7 downto 0);

begin

cmd_byte <= reg_addr_read or x"80";
cmd_byte_2 <= std_logic_vector((unsigned(cmd_byte) + 1));
cmd_byte_3 <= std_logic_vector((unsigned(cmd_byte) + 2));
cmd_byte_4 <= std_logic_vector((unsigned(cmd_byte) + 3));
cmd_byte_5 <= std_logic_vector((unsigned(cmd_byte) + 4));
cmd_byte_6 <= std_logic_vector((unsigned(cmd_byte) + 5));



--cmd_byte   <= x"83";
--cmd_byte_2 <= x"84";
--cmd_byte_3 <= x"85";

--cmd_byte_4 <= x"83";
--cmd_byte_5 <= x"84";
--cmd_byte_6 <= x"85";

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
      -- READ PHASE (count 8 → 15)
      -----------------------------------------------------------------
      elsif count <= 15 and count >=8 then
        sclk_enable <= '1';  -- clock ON
        MOSI <= '0';   
      -----------------------------------------------------------------
      -- DEAD PHASE (count 16 → 23)
      -----------------------------------------------------------------
      elsif count <= 23 and count >=16 then
        sclk_enable <= '0';  -- clock ON
        MOSI <= '0';  
        cs_signal  <= '1';
--#########################################################################################        
        
      -----------------------------------------------------------------
      -- COMMAND PHASE (count 24 → 31)
      -----------------------------------------------------------------
      elsif count <= 31 and count >=24 then
        cs_signal <= '0';
        sclk_enable <= '1';  -- clock ON
        MOSI <= cmd_byte_2(31 - count);
      -----------------------------------------------------------------
      -- READ PHASE (count 32 → 39)
      -----------------------------------------------------------------
      elsif count <= 39 and count >=32 then
        sclk_enable <= '1';  -- clock ON
        MOSI <= '0';         -- dummy
      -----------------------------------------------------------------
      -- DEAD PHASE (count 40 → 47)
      -----------------------------------------------------------------
      elsif count <= 47 and count >=40 then
        sclk_enable <= '0';  -- clock ON
        MOSI <= '0'; 
        cs_signal  <= '1';
--#########################################################################################  

      -----------------------------------------------------------------
      -- COMMAND PHASE 
      -----------------------------------------------------------------
      elsif count <= 55 and count >=48 then
        cs_signal <= '0';
        sclk_enable <= '1';  -- clock ON
        MOSI <= cmd_byte_3(55 - count);
      -----------------------------------------------------------------
      -- READ PHASE 
      -----------------------------------------------------------------
      elsif count <= 63 and count >=56 then
        sclk_enable <= '1';  -- clock ON
        MOSI <= '0';         -- dummy
      -----------------------------------------------------------------
        -- DEAD PHASE (count 40 → 47)
        -----------------------------------------------------------------
      elsif count <= 71 and count >=64 then
          sclk_enable <= '0';  -- clock ON
          MOSI <= '0'; 
          cs_signal  <= '1';        
        
--#########################################################################################          
      
        -----------------------------------------------------------------
        -- COMMAND PHASE 
        -----------------------------------------------------------------
        elsif count <= 79 and count >=72 then
          cs_signal <= '0';
          sclk_enable <= '1';  -- clock ON
          MOSI <= cmd_byte_4(79 - count);
        -----------------------------------------------------------------
        -- READ PHASE 
        -----------------------------------------------------------------
        elsif count <= 87 and count >=80 then
          sclk_enable <= '1';  -- clock ON
          MOSI <= '0';         -- dummy
        -----------------------------------------------------------------
          -- DEAD PHASE (count 40 → 47)
          -----------------------------------------------------------------
        elsif count <= 95 and count >=88 then
            sclk_enable <= '0';  -- clock ON
            MOSI <= '0'; 
            cs_signal  <= '1'; 
            
--#########################################################################################                

        
              -----------------------------------------------------------------
        -- COMMAND PHASE (count 24 → 31)
        -----------------------------------------------------------------
        elsif count <= 103 and count >=96 then
          cs_signal <= '0';
          sclk_enable <= '1';  -- clock ON
          MOSI <= cmd_byte_5(103 - count);
        -----------------------------------------------------------------
        -- READ PHASE (count 32 → 39)
        -----------------------------------------------------------------
        elsif count <= 111 and count >=104 then
          sclk_enable <= '1';  -- clock ON
          MOSI <= '0';         -- dummy
        -----------------------------------------------------------------
        -- DEAD PHASE (count 40 → 47)
        -----------------------------------------------------------------
        elsif count <= 119 and count >= 112 then
          sclk_enable <= '0';  -- clock ON
          MOSI <= '0'; 
          cs_signal  <= '1';
  
--#########################################################################################           
        
                      -----------------------------------------------------------------
        -- COMMAND PHASE (count 24 → 31)
        -----------------------------------------------------------------
        elsif count <= 127 and count >=120 then
          cs_signal <= '0';
          sclk_enable <= '1';  -- clock ON
          MOSI <= cmd_byte_6(127 - count);
        -----------------------------------------------------------------
        -- READ PHASE (count 32 → 39)
        -----------------------------------------------------------------
        elsif count <= 135 and count >= 128 then
          sclk_enable <= '1';  -- clock ON
          MOSI <= '0';         -- dummy

        end if;
--#########################################################################################   
        
      count <= count + 1;
      -----------------------------------------------------------------
      -- STOP 
      -----------------------------------------------------------------
      if count = 136 then
        cs_signal  <= '1';
        data_ready <= '1';
        count      <= 0;
        sclk_enable <= '0'; 
      end if;
    else
      -- reset
      cs_signal   <= '1';
      MOSI        <= '0';
      sclk_enable <= '0';
      data_ready  <= '0';
      count       <=  0;
    end if;
  end if;
end process;


data_process: process(sclk_signal)
begin
    if rising_edge(sclk_signal) then
        if count <= 16 and count >=9 then
            data24_p(32 - count) <= MISO;  -- maps to data8(7..0)
        end if;
        
        if count <= 40 and count >=33 then
            data24_p(48 - count) <= MISO;  -- maps to data8(7..0)
        end if;
        
        if count <= 64 and count >=57 then
            data24_p(64 - count) <= MISO;  -- maps to data8(7..0)
        end if;   
        
        
        
        if count <= 88 and count >=81 then
            data24_T(104 - count) <= MISO;  -- maps to data8(7..0)
        end if; 
        
        if count <= 112 and count >=105 then
            data24_T(120 - count) <= MISO;  -- maps to data8(7..0)
        end if; 
        
        if count <= 136 and count >=129 then
            data24_T(136 - count) <= MISO;  -- maps to data8(7..0)
        end if;      
    end if;
end process;





data_rdy <= data_ready;
data_reg <= data24_T & data24_p;
CS <= cs_signal;

end Behavioral;
