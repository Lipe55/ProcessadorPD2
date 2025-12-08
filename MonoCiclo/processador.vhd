library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity processador is
    port(
        clock : in std_logic;
        reset : in std_logic;
        -- Portas de Debug para o ModelSim
        debug_pc      : out std_logic_vector(7 downto 0);
        debug_instr   : out std_logic_vector(23 downto 0);
        debug_op1     : out std_logic_vector(15 downto 0);
        debug_op2     : out std_logic_vector(15 downto 0);
        debug_alu_res : out std_logic_vector(15 downto 0)
    );
end entity;

architecture behavior of processador is

    -- Definição de Tipos
    type t_reg_bank is array (0 to 15) of std_logic_vector(15 downto 0);
    type t_mem_inst is array (0 to 255) of std_logic_vector(23 downto 0);
    type t_mem_data is array (0 to 255) of std_logic_vector(15 downto 0);

    -- Sinais Internos
    signal pc : unsigned(7 downto 0);
    signal registers : t_reg_bank;
    signal ram_data : t_mem_data := (others => (others => '0'));

    signal instruction : std_logic_vector(23 downto 0);
    signal opcode      : std_logic_vector(3 downto 0);
    signal r_dest      : integer range 0 to 15;
    signal r_src1      : integer range 0 to 15;
    signal r_src2      : integer range 0 to 15;
    signal imm_addr    : std_logic_vector(7 downto 0);
    signal imm_ext     : std_logic_vector(15 downto 0);

    signal op1_val : std_logic_vector(15 downto 0);
    signal op2_val : std_logic_vector(15 downto 0);
    signal alu_res : std_logic_vector(15 downto 0);
    signal mult_full : std_logic_vector(31 downto 0);
    signal take_branch : std_logic;

    -- PROGRAMA DE VALIDAÇÃO (Loop, Aritmética, Memória)
    signal mem_rom : t_mem_inst := (
        0 => x"010000", -- LDI R1, 0
        1 => x"02000A", -- LDI R2, 10
        2 => x"030001", -- LDI R3, 1
        3 => x"040003", -- LDI R4, 3
        4 => x"501209", -- BEQ R1, R2, 9  (Salta se R1==R2)
        5 => x"111300", -- ADD R1, R1, R3
        6 => x"851002", -- ADDI R5, R1, 2
        7 => x"B63002", -- MULI R6, R3, 2
        8 => x"374600", -- MUL R7, R4, R6
        9 => x"987001", -- SUBI R8, R7, 1
        10=> x"298600", -- SUB R9, R8, R6
        11=> x"70900F", -- SW R9, 15
        12=> x"AA000F", -- LW R10, 15
        13=> x"400004", -- JMP 4
        14=> x"0F00FF", -- LDI R15, 255 (FIM)
        others => x"000000"
    );

begin

    -- 1. Busca e Decodificação
    instruction <= mem_rom(to_integer(pc));
    opcode   <= instruction(23 downto 20);
    r_dest   <= to_integer(unsigned(instruction(19 downto 16)));
    r_src1   <= to_integer(unsigned(instruction(15 downto 12)));
    r_src2   <= to_integer(unsigned(instruction(11 downto 8)));
    imm_addr <= instruction(7 downto 0);
    
    imm_ext <= std_logic_vector(resize(signed(imm_addr), 16));
    op1_val <= registers(r_src1);
    op2_val <= registers(r_src2);

    -- 2. ULA
    mult_full <= std_logic_vector(signed(op1_val) * signed(op2_val));

    process(opcode, op1_val, op2_val, imm_ext, mult_full, ram_data, imm_addr)
    begin
        alu_res <= (others => '0');
        take_branch <= '0';
        case opcode is
            when "0000" => alu_res <= imm_ext; -- LDI
            when "0001" => alu_res <= std_logic_vector(signed(op1_val) + signed(op2_val)); -- ADD
            when "0010" => alu_res <= std_logic_vector(signed(op1_val) - signed(op2_val)); -- SUB
            when "0011" => alu_res <= mult_full(15 downto 0); -- MUL
            when "0101" => if op1_val = op2_val then take_branch <= '1'; end if; -- BEQ
            when "0110" => if op1_val /= op2_val then take_branch <= '1'; end if; -- BNE
            when "1000" => alu_res <= std_logic_vector(signed(op1_val) + signed(imm_ext)); -- ADDI
            when "1001" => alu_res <= std_logic_vector(signed(op1_val) - signed(imm_ext)); -- SUBI
            when "1010" => alu_res <= ram_data(to_integer(unsigned(imm_addr))); -- LW
            
            -- CORREÇÃO DO MULI (Uso do resize)
            when "1011" => alu_res <= std_logic_vector(resize(signed(op1_val) * signed(imm_ext), 16));
            
            when others => null;
        end case;
    end process;

    -- 3. Atualização de Estado (Síncrono)
    process(clock, reset)
    begin
        if reset = '1' then
            pc <= (others => '0');
            registers <= (others => (others => '0'));
        elsif rising_edge(clock) then
            -- Write Back (R0 fixo em 0)
            if r_dest /= 0 then
                case opcode is
                    when "0000"|"0001"|"0010"|"0011"|"1000"|"1001"|"1010"|"1011" => 
                        registers(r_dest) <= alu_res;
                    when others => null;
                end case;
            end if;
            
            -- Memória (SW)
            if opcode = "0111" then 
                ram_data(to_integer(unsigned(imm_addr))) <= registers(r_src1);
            end if;
            
            -- Lógica de PC (CORREÇÃO FINAL DO BRANCH: Tudo em Unsigned)
            if opcode = "0100" then 
                pc <= unsigned(imm_addr); -- JMP
            elsif take_branch = '1' then 
                -- Soma direta sem sinal. Funciona para avançar ou recuar.
                pc <= pc + 1 + unsigned(imm_ext(7 downto 0)); 
            else 
                pc <= pc + 1;
            end if;
        end if;
    end process;

    -- Saídas
    debug_pc      <= std_logic_vector(pc);
    debug_instr   <= instruction;
    debug_op1     <= op1_val;
    debug_op2     <= op2_val;
    debug_alu_res <= alu_res;

end behavior;