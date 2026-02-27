library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library UNISIM;
use UNISIM.VComponents.all;

entity top is
    generic (
        baud                : positive := 921600;
        clock_frequency     : positive := 100_000_000
    );
    port (  
        clock                   :   in      std_logic;
        user_reset              :   in      std_logic;  
        control                 :   in      std_logic_vector(3 downto 0); 
        usb_rs232_rxd           :   in      std_logic;
        usb_rs232_txd           :   out     std_logic;
        led2_r                  :   out     std_logic;
        led3_b                  :   out     std_logic;

-------------------SPI Ports--------------------------------------------------
        SCLK                    :   out     std_logic;
        CS                      :   out     std_logic;
        MISO                    :   in      std_logic;
        MOSI                    :   out     std_logic ;
        test1                    :   out     std_logic; 
        test2                    :   out     std_logic; 
        
      -- Ethernet MII  DP83848J
        eth_ref_clk             : out std_logic;                    -- Reference Clock X1
        eth_mdc                 : out std_logic;
        eth_mdio                : inout std_logic;
        eth_rstn                : out std_logic;                    -- Reset Phy
        eth_rx_clk              : in  std_logic;                     -- Rx Clock
        eth_rx_dv               : in  std_logic;                     -- Rx Data Valid
        eth_rxd                 : in  std_logic_vector(3 downto 0);  -- RxData
        eth_rxerr               : in  std_logic;                     -- Receive Error
        eth_col                 : in  std_logic;                     -- Ethernet Collision
        eth_crs                 : in  std_logic;                     -- Ethernet Carrier Sense
        eth_tx_clk              : in  std_logic;                     -- Tx Clock
        eth_tx_en               : out std_logic;                     -- Transmit Enable
        eth_txd                 : out std_logic_vector(3 downto 0);  -- Transmit Data
        -- SPI Flash Mem
        qspi_cs                 : out std_logic;        
        qspi_dq                 : inout std_logic_vector(3 downto 0)   -- dg(0) is MOSI, dq(1) MISO       
    );
end top;

architecture rtl of top is
    
    -----Common conrol signals----------------------------------------------------------------------------
    signal command_execute_READ , command_execute_WRITE ,checkControl  : std_logic := '0';
    signal command                        : std_logic_vector (7 downto 0);
    signal command_enable                 : std_logic := '0';
    
    
    -----Rx Tx of USB--------------------------------------------------------------------------------------
    signal tx, rx, rx_sync, reset, reset_sync       : std_logic;
    signal fifo_data_in_stb_t , fifo_data_out_stb   : std_logic;
    signal  fifo_data_in_t,fifo_data_out            : std_logic_vector ( 7 downto 0);
    signal fifo_empty, fifo_full_t                  : std_logic;
    signal sendLogic                                : std_logic := '0';
    
    
    ---ADC signals ------------------------------------------------------------------------------------------
    signal data_ready                                 : std_logic ;

    signal start_conv                                 : std_logic:= '0';
    signal high                                       : std_logic := '1';
    signal low                                        : std_logic := '0';
    signal timerCount                                 : unsigned(23 downto 0) := "000000000000000000000000";
    signal TimeADC                                    : std_logic_vector(31 downto 0);
    signal DataTypeADC                                : std_logic_vector(7 downto 0);
    signal DeviceID_ADC                               : std_logic_vector(7 downto 0);
    signal TransmitDataADC                            : std_logic_vector(15 downto 0);
    
    
    ---Transmit control signals -----------------------------------------------------------------------------
    type  Tranmitcontrol is  (ADC_Transmit, Loopback, ADC2_transmit);
    signal DataTranmitActive, ADCreadActive           : std_logic:='0';
    signal DataTime                                   : std_logic_vector(31 downto 0);
    signal DataType                                   : std_logic_vector(7 downto 0);
    signal DeviceID                                   : std_logic_vector(7 downto 0);
    signal TransmitData                               : std_logic_vector(15 downto 0);
    signal byteCount                                  : unsigned(3 downto 0):="0000";
    signal TX_wait_ack ,ack_received                  : std_logic;
    
    ---Timer control signal     -----------------------------------------------------------------------------
    signal TimeCounter                                : unsigned(31 downto 0):= (others=>'0');
    signal TimeCounterTmp                             : std_logic_vector(31 downto 0):= (others=>'0');
    signal ReduceSpeed                                : unsigned(27 downto 0):= (others=>'0');
    signal dataCount                                  : unsigned(15 downto 0):= (others=>'0');
    signal resetTimer                                 : std_logic := '0';
    
    ---State Declaration-------------------------------------------------------------------------------------
    type adc_state is (START_READ, STOP_READ, IDLE);
    signal adc_read_state : adc_state := IDLE ;
    
 ------- Control SIgnals and states----------------------------------------------------------------------------
    signal readActive                                 : std_logic := '0';
    signal stateActive                                : unsigned(1 downto 0):="00";
    signal readState                                  : std_logic:='0';
    signal readCount, readCount_eth                   : unsigned(3 downto 0):= "0000";
    signal stateRx1, stateRx2, stateRx3, stateRx4     : std_logic := '0'; 
    signal stateRx1_eth, stateRx2_eth, stateRx3_eth   : std_logic := '0'; 
    signal readDone, readDone_eth                     : std_logic := '0';
    signal rxDataReady, rxDataReady_eth               : std_logic := '0';
    signal sendCount,countTxdata                      : unsigned(3 downto 0) := "0000";
    signal receiveCount, receiveCount_eth             : unsigned(4 downto 0):= "00000";
    signal Txdone, Txdone_eth                         : std_logic := '0';
    type reg_array_type is array (0 to 7) of std_logic_vector(7 downto 0);
    signal Rxdata, Txdata : reg_array_type := (others => (others => '0'));
    type reg_array_type_eth is array (0 to 9) of std_logic_vector(7 downto 0);
    signal Rxdata_eth, Txdata_eth : reg_array_type_eth := (others => (others => '0'));
    
 ---------------80MHz signal-----------------------------------------------------------------------------------
   signal clk_80                                      : std_logic;
   signal clk_160                                     : std_logic;
   signal locked1                                     : std_logic;
   
----------------16 MHz Signal---------------------------------------------------------------------------------
  signal Clk_16M   , clk_1M                           : std_logic := '0';
  signal count_1M                                     : integer := 0;
  signal locked2                                      : std_logic;
    
  ---------------------   Ethernet Signals --------------------------------
  signal fifo_full_t_ethernet                             : std_logic;
  signal fifo_data_in_stb_t_ethernet                      : std_logic;
  signal fifo_data_in_t_ethernet                          : std_logic_vector(7 downto 0);
  signal fifo_empty_r_ethernet                             : std_logic;
  signal fifo_data_out_stb_r_ethernet                      : std_logic;
  signal fifo_data_out_r_ethernet                          : std_logic_vector(7 downto 0);
  
  
  signal flag                                              : std_logic;
  signal bytecnt                                           : unsigned(3 downto 0) := "0000";
  
  
  ------------------ spi --------------------------------------------------
  signal SCLK_signal , MOSI_SIGNAL                         : std_logic;
  signal SCLK_signal_WRITE : std_logic;
  signal MOSI_SIGNAL_WRITE : std_logic;
  signal MISO_WRITE        : std_logic;
  signal CS_WRITE          : std_logic;
  signal SCLK_signal_READ  : std_logic;
  signal MOSI_SIGNAL_READ  : std_logic;
  signal MISO_READ         : std_logic;
  signal CS_READ           : std_logic;
  signal data_ready_READ , data_ready_Write , start_conv_read , start_conv_WRITE : std_logic;
  signal reg_addr_read ,  reg_addr_write , data_write : std_logic_vector(7 downto 0);
  signal data                                         : std_logic_vector(47 downto 0);
    
    
    
-----------------16MHz clk ------------------------------------------------------------------------------------
component clk_wiz_0
port(
   clk_out1   : out std_logic;
   clk_out2   : out std_logic;
   clk_out3   : out std_logic;
   reset      : in  std_logic;
   locked     : out std_logic;
   clk_in1    : in std_logic
    );
end component;



component DPS310_SPI_READ
  Port (
    start_conv : in std_logic;
    data_rdy : out std_logic;
    data_reg : out std_logic_vector(47 downto 0);
    reg_addr_read : in  std_logic_vector(7 downto 0);
    clk_1M  : in  std_logic;
    SCLK : out std_logic;
    MOSI : out std_logic;
    MISO : in  std_logic;
    CS   : out std_logic
    );
end component;

component DPS310_SPI_WRITE
  Port (
    start_conv : in std_logic;
    data_rdy : out std_logic;
    reg_TO_WRITE   : in std_logic_vector(7 downto 0);
    DATA_TO_WRITE  : in std_logic_vector(7 downto 0);
    clk_1M  : in  std_logic;
    SCLK : out std_logic;
    MOSI : out std_logic;
    MISO : in  std_logic;
    CS   : out std_logic
    );
end component;
       
  ------------uart_command component declaration----------------------------------------------------------------    
      
    component UartCommand is
        generic (
            baud                : positive;
            clock_frequency     : positive
        );
        port(  
        clock                   : in   std_logic;
        reset                   : in   std_logic;  
        rx                      : in   std_logic;
        tx                      : out  std_logic;
        fifo_empty              : out  std_logic;
        fifo_full_t             : out  std_logic;
        fifo_data_in_stb_t      : in   std_logic;
        fifo_data_out_stb       : in   std_logic;
        fifo_data_in_t          : in   std_logic_vector(7 downto 0);
        fifo_data_out           : out  std_logic_vector(7 downto 0)
        );
    end component UartCommand;
 
 ---------------------------Ethernet Component Declaration----------------------------
    component ethernet is 
      Port (
         clock                  : in STD_LOGIC;
         Reset                  : in std_logic;
         
         ----FIFO  pins----------------
        fifo_empty              : out   std_logic;
        fifo_full_t             : out  std_logic;
        fifo_data_in_stb_t      : in   std_logic;
        fifo_data_out_stb       : in   std_logic;
        fifo_data_in_t          : in   std_logic_vector(7 downto 0);
        fifo_data_out           : out  std_logic_vector(7 downto 0);

        -- Ethernet MII  DP83848J
        eth_ref_clk             : out std_logic;                    -- Reference Clock X1
        eth_mdc                 : out std_logic;
        eth_mdio                : inout std_logic;
        eth_rstn                : out std_logic;                    -- Reset Phy
        eth_rx_clk              : in  std_logic;                     -- Rx Clock
        eth_rx_dv               : in  std_logic;                     -- Rx Data Valid
        eth_rxd                 : in  std_logic_vector(3 downto 0);  -- RxData
        eth_rxerr               : in  std_logic;                     -- Receive Error
        eth_col                 : in  std_logic;                     -- Ethernet Collision
        eth_crs                 : in  std_logic;                     -- Ethernet Carrier Sense
        eth_tx_clk              : in  std_logic;                     -- Tx Clock
        eth_tx_en               : out std_logic;                     -- Transmit Enable
        eth_txd                 : out std_logic_vector(3 downto 0);  -- Transmit Data
        
        -- SPI Flash Mem
        qspi_cs                 : out std_logic;        
        qspi_dq                 : inout std_logic_vector(3 downto 0)   -- dg(0) is MOSI, dq(1) MISO
         );   
    end component ethernet;

begin

   
    --------------Ethernet instance -------------------
      Ethernet_Instance : ethernet 
      Port map(
         clock                  => clock,
         Reset                  => Reset,
         ----FIFO  pins----------------
        fifo_empty             => fifo_empty_r_ethernet ,
        fifo_full_t            => fifo_full_t_ethernet,
        fifo_data_in_stb_t     => fifo_data_in_stb_t_ethernet,
        fifo_data_out_stb      =>  fifo_data_out_stb_r_ethernet,   
        fifo_data_in_t         => fifo_data_in_t_ethernet,
        fifo_data_out          => fifo_data_out_r_ethernet, 
        -- Ethernet MII  DP83848J
        eth_ref_clk             => eth_ref_clk,              -- Reference Clock X1
        eth_mdc                 => eth_mdc,
        eth_mdio                => eth_mdio,
        eth_rstn                => eth_rstn,                    -- Reset Phy
        eth_rx_clk              => eth_rx_clk,                    -- Rx Clock
        eth_rx_dv               => eth_rx_dv,                     -- Rx Data Valid
        eth_rxd                 => eth_rxd,  -- RxData
        eth_rxerr               => eth_rxerr,                     -- Receive Error
        eth_col                 => eth_col,                    -- Ethernet Collision
        eth_crs                 => eth_crs,                    -- Ethernet Carrier Sense
        eth_tx_clk              => eth_tx_clk,                     -- Tx Clock
        eth_tx_en               => eth_tx_en,                     -- Transmit Enable
        eth_txd                 => eth_txd,   -- Transmit Data
        -- SPI Flash Mem
        qspi_cs                 => qspi_cs,        
        qspi_dq                 => qspi_dq   -- dg(0) is MOSI, dq(1) MISO
         );   

    ----------------------------------------------------------------------------
    --  USB Uart_Command instantiation
    ----------------------------------------------------------------------------
    UartCommandInstance : UartCommand
    generic map (
        baud                => 921600,
        clock_frequency     => clock_frequency
    )
    port map (  
        clock               => clock,
        reset               => reset,    
        rx                  => rx,
        tx                  => tx,
        fifo_empty          => fifo_empty,
        fifo_full_t         => fifo_full_t,
        fifo_data_in_stb_t  =>   fifo_data_in_stb_t,
        fifo_data_out_stb   =>  fifo_data_out_stb,
        fifo_data_in_t      =>  fifo_data_in_t ,   
        fifo_data_out       =>  fifo_data_out
       
    );
 

   
    --- 16 MHz AND 80mhz clk_out;
    ClockGen : clk_wiz_0
    port map(
    clk_out1  =>  Clk_16M,
    clk_out2  =>  clk_80,
    clk_out3  =>  clk_160,
    reset     =>  reset,
    locked    =>  locked2,
    clk_in1   =>  clock
    );
    
    
    
    DPS310_READ_instance : DPS310_SPI_READ
    port map (
        start_conv => command_execute_READ,
        data_rdy => data_ready_READ,
        data_reg  => data,
        reg_addr_read => reg_addr_read,
        clk_1M =>  clk_1M,
        SCLK  => SCLK_signal_READ,
        MOSI  => MOSI_SIGNAL_READ,
        MISO  => MISO_READ,
        CS   => CS_READ
    );
    
    DPS310_write_instance : DPS310_SPI_WRITE
    port map (
        start_conv => command_execute_WRITE,
        data_rdy => data_ready_WRITE,
        reg_TO_WRITE  => reg_addr_write,
        DATA_TO_WRITE => data_write,
        clk_1M =>  clk_1M,
        SCLK  => SCLK_signal_WRITE,
        MOSI  => MOSI_SIGNAL_WRITE,
        MISO  => MISO_WRITE,
        CS   => CS_WRITE
    );
    

    
    -- Deglitch inputs
    ----------------------------------------------------------------------------
    deglitch : process (clock)
    begin
        if rising_edge(clock) then
            rx_sync         <= usb_rs232_rxd;
            rx              <= rx_sync;
            reset_sync      <= user_reset;
            reset           <= reset_sync;
            usb_rs232_txd   <= tx;
        end if;
    end process;
    
    
    clk_1m_process : process (clock)
    begin
        if (rising_edge(clock)) then    
            if (count_1M = 50) then
                clk_1M <= not clk_1M;
                count_1M <= 0;
            else 
                count_1M <= count_1M + 1;
            end if;
        end if;
    end process;
     
    ----------------------------TimeStamp  Process---------------------------------------------------------------------------------
    
    timestampProcess : process(clock, resetTimer)
    begin
        if rising_edge(clock) then  
            if reset = '1' or resetTimer = '1' then
                ReduceSpeed <= x"0000000";
                TimeCounter <= x"00000000";
            else  
                --if ReduceSpeed = x"5F5E100" then  ---to convert 100MHz to 1 Hz
                if ReduceSpeed = x"989680" then  ---to convert 100MHz to 10 Hz
                    TimeCounter <= TimeCounter + 1;
                    ReduceSpeed <= x"0000000";
                else  
                    ReduceSpeed <= ReduceSpeed + 1;
                end if;
            end if;
            TimeCounterTmp <= std_logic_vector(TimeCounter);
        end if;
    end process;   

---------------------------ADC process------------------------------------------------  
    SPI:  process(clock, fifo_data_in_stb_t, fifo_data_in_stb_t_ethernet,command_execute_READ ,command_execute_WRITE )
    begin
        if rising_edge(clock) then
            if reset = '1' then
                -- Reset
                command_execute_READ    <= '0';
                command_execute_WRITE   <= '0';
                fifo_data_out_stb  <= '0';
                start_conv          <= '0';
                high               <= '1';
                low                <= '0';
                timerCount         <= (others => '0');
            else
                -- Default deassert
                fifo_data_out_stb  <= '0';
                if resetTimer = '1' then
                    resetTimer <= '0';
                end if;
                        
---------------------------Strobe the device--------------------------------------------------               
            
                if (command_execute_READ = '1' and data_ready_READ ='0') then
                    start_conv_READ <= '1';
                elsif (data_ready_READ = '1') then
                    start_conv_READ <= '0';
                end if;
                
                if (command_execute_WRITE = '1' and data_ready_WRITE ='0') then
                    start_conv_WRITE <= '1';
                elsif (data_ready_WRITE = '1') then
                    start_conv_WRITE <= '0';
                    command_execute_WRITE <='0';
                end if;
                    
                           
    ---------------------------Reading the Command--------------------------------------------------
                if fifo_empty = '0' and sendLogic = '0'  then
                    fifo_data_out_stb       <= '1';
                    
                    ------------ Write -----------
                    
                    if fifo_data_out =    x"30" then
                        command_execute_WRITE <= '1';
                        reg_addr_write <= x"06";
                        data_write <= x"00" ;
                        command <= fifo_data_out;
                    elsif fifo_data_out = x"31" then
                        command_execute_WRITE <= '1';
                        reg_addr_write <= x"07";
                        data_write <= x"80" ;
                        command <= fifo_data_out;
                    elsif fifo_data_out = x"32" then
                        command_execute_WRITE <= '1';
                        reg_addr_write <= x"08";
                        data_write <= x"07" ;
                        command <= fifo_data_out;
                        
                    ----------- Read ------------    
                        
                    elsif fifo_data_out = x"33" then -------- "0x03"
                        command_execute_READ <= '1';
                        command <= fifo_data_out;
                        reg_addr_read <= x"00"; 
                    elsif fifo_data_out = x"34" then -------- "0x04"
                        command_execute_READ <= '1';
                        command <= fifo_data_out;
                        reg_addr_read <= x"00";
--                    elsif fifo_data_out = x"35" then -------- "0x05"
--                        command_execute_READ <= '1';
--                        command <= fifo_data_out;
--                        reg_addr_read <= x"05";
                    else    
                        command_execute_READ <= '0';
                        command_execute_WRITE <= '0';
                        sendLogic <= sendLogic xor '1';
                        if fifo_data_out = x"33" then
                            resetTimer <= '1';
                        end if;
                    end if;
            end if;
            
            
 ------------------------ Transmission -----------------------------------------------------           

                if (command_execute_READ = '1' and data_ready_READ = '1') then  -------------- need to change that to (data_ready = '1') 
                   case byteCount is
                        when "0000" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= command;
                            fifo_data_in_t_ethernet <= command;
                        when "0001" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data(47 DOWNTO 40);
                            fifo_data_in_t_ethernet <= data(47 DOWNTO 40);
                        when "0010" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data(39 DOWNTO 32) ;
                            fifo_data_in_t_ethernet <= data(39 DOWNTO 32) ;
                        when "0011" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data (31 downto 24);
                            fifo_data_in_t_ethernet <= data (31 downto 24);
                        when "0100" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data (23 downto 16);
                            fifo_data_in_t_ethernet <= data (23 downto 16);
                        when "0101" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data (15 downto 8);
                            fifo_data_in_t_ethernet <= data (15 downto 8);
                        when "0110" =>
                            fifo_data_in_stb_t       <= '1';
                            fifo_data_in_stb_t_ethernet <= '1';
                            byteCount <= byteCount +"0001";
                            fifo_data_in_t <= data (7 downto 0);
                            fifo_data_in_t_ethernet <= data (7 downto 0);                                                                                                
                        when others =>
                            byteCount <= "0000";
                            fifo_data_in_stb_t <= '0';
                            fifo_data_in_stb_t_ethernet <= '0';
                            DataTranmitActive <= '0';
                            ADCreadActive <= '0';
                            command_execute_READ <= '0';
                    end case;
                end if; 
             end if;
      end if;
    end process;

--  SCLK <= SCLK_signal;
--  MOSI <= MOSI_SIGNAL;
  
  
  SCLK <= SCLK_signal_WRITE when COMMAND_EXECUTE_WRITE = '1'
      else SCLK_signal_READ;
  
  MOSI <= MOSI_SIGNAL_WRITE when COMMAND_EXECUTE_WRITE = '1'
      else MOSI_SIGNAL_READ;
  
  CS <= CS_WRITE when COMMAND_EXECUTE_WRITE = '1'
      else CS_READ;
  
  MISO_WRITE <= MISO when COMMAND_EXECUTE_WRITE = '1' else '0';
  MISO_READ  <= MISO when COMMAND_EXECUTE_READ = '1' else '0';
  
  
--  led3_b <= newData;
  led2_r <= data_ready;
  test1 <= SCLK_signal;
  test2 <= MOSI_SIGNAL;
end rtl;
