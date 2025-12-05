library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_processador is
end entity;

architecture behavior of tb_processador is

    -- Componente com as novas portas de debug
    component processador is
        port(
            clock         : in std_logic;
            reset         : in std_logic;
            debug_pc      : out std_logic_vector(7 downto 0);
            debug_instr   : out std_logic_vector(23 downto 0);
            debug_op1     : out std_logic_vector(15 downto 0);
            debug_op2     : out std_logic_vector(15 downto 0);
            debug_alu_res : out std_logic_vector(15 downto 0)
        );
    end component;
    
    -- Sinais para conectar no componente
    signal clock_sg      : std_logic := '0';
    signal reset_sg      : std_logic := '1';
    
    signal pc_out        : std_logic_vector(7 downto 0);
    signal instr_out     : std_logic_vector(23 downto 0);
    signal op1_out       : std_logic_vector(15 downto 0);
    signal op2_out       : std_logic_vector(15 downto 0);
    signal reg_val_out   : std_logic_vector(15 downto 0);

begin

    -- Instancia o processador 
    inst_processador : processador
        port map(
            clock         => clock_sg,
            reset         => reset_sg,
            debug_pc      => pc_out,
            debug_instr   => instr_out,
            debug_op1     => op1_out,
            debug_op2     => op2_out,
            debug_alu_res => reg_val_out
        );

    -- Gerador de Clock: inverte a cada 5ns (Período = 10ns)
    clock_sg <= not clock_sg after 5 ns;

    -- Processo de Estímulo
    process
    begin
        -- 1. Reset inicial
        reset_sg <= '1';
        wait for 10 ns;
        
        -- 2. Solta o reset e deixa rodar
        reset_sg <= '0';
        
        -- O processador vai buscar as instruções da ROM interna.
        -- Esperamos tempo suficiente para o loop rodar várias vezes.
        wait for 600 ns;
        
        -- Encerra simulação (opcional, dependendo do simulador)
        assert false report "Fim da Simulação" severity failure;
        wait;
    end process;

end behavior;