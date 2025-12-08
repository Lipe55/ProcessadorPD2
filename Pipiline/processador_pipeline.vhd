rary ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity processador is
    port(
        clock : in std_logic;
        reset : in std_logic;
        -- Debug Ports
        debug_pc      : out std_logic_vector(7 downto 0);
        debug_instr   : out std_logic_vector(23 downto 0);
        debug_op1     : out std_logic_vector(15 downto 0);
        debug_op2     : out std_logic_vector(15 downto 0);
        debug_alu_res : out std_logic_vector(15 downto 0)
    );
end entity;

architecture pipeline of processador is

    -- Tipos
    type t_reg_bank is array (0 to 15) of std_logic_vector(15 downto 0);
    type t_mem_inst is array (0 to 255) of std_logic_vector(23 downto 0);
    type t_mem_data is array (0 to 255) of std_logic_vector(15 downto 0);

    -- Sinais Globais
    signal registers : t_reg_bank := (others => (others => '0'));
    signal ram_data  : t_mem_data := (others => (others => '0'));

    -- Sinais IF
    signal pc : unsigned(7 downto 0) := (others => '0');
    signal pc_next : unsigned(7 downto 0);
    signal if_instr : std_logic_vector(23 downto 0);

    -- REGISTRADOR IF/ID (Desmembrado)
    signal reg_if_id_pc    : unsigned(7 downto 0);
    signal reg_if_id_instr : std_logic_vector(23 downto 0);
    signal reg_if_id_valid : std_logic;

    -- Sinais ID
    signal id_opcode : std_logic_vector(3 downto 0);
    signal id_rs1, id_rs2, id_rd : integer range 0 to 15;
    signal id_op1_val, id_op2_val : std_logic_vector(15 downto 0);
    signal id_imm_ext : std_logic_vector(15 downto 0);
    -- Controle ID
    signal ctrl_reg_write, ctrl_mem_write, ctrl_mem_read, ctrl_branch, ctrl_jump : std_logic;

    -- REGISTRADOR ID/EX (Desmembrado)
    signal reg_id_ex_pc        : unsigned(7 downto 0);
    signal reg_id_ex_op1       : std_logic_vector(15 downto 0);
    signal reg_id_ex_op2       : std_logic_vector(15 downto 0);
    signal reg_id_ex_imm_ext   : std_logic_vector(15 downto 0);
    signal reg_id_ex_rs1       : integer range 0 to 15;
    signal reg_id_ex_rs2       : integer range 0 to 15;
    signal reg_id_ex_rd        : integer range 0 to 15;
    signal reg_id_ex_reg_write : std_logic;
    signal reg_id_ex_mem_write : std_logic;
    signal reg_id_ex_mem_read  : std_logic;
    signal reg_id_ex_alu_op    : std_logic_vector(3 downto 0);
    signal reg_id_ex_valid     : std_logic;

    -- Sinais EX
    signal ex_alu_in_a, ex_alu_in_b : std_logic_vector(15 downto 0);
    signal ex_alu_res : std_logic_vector(15 downto 0);
    signal ex_mult_res : std_logic_vector(31 downto 0);
    signal ex_take_branch : std_logic;
    signal ex_branch_target : unsigned(7 downto 0);
    signal fwd_a, fwd_b : std_logic_vector(1 downto 0);

    -- REGISTRADOR EX/MEM (Desmembrado)
    signal reg_ex_mem_alu_res    : std_logic_vector(15 downto 0);
    signal reg_ex_mem_write_data : std_logic_vector(15 downto 0);
    signal reg_ex_mem_rd         : integer range 0 to 15;
    signal reg_ex_mem_reg_write  : std_logic;
    signal reg_ex_mem_mem_write  : std_logic;
    signal reg_ex_mem_mem_read   : std_logic;
    signal reg_ex_mem_valid      : std_logic;

    -- Sinais MEM
    signal mem_read_data : std_logic_vector(15 downto 0);

    -- REGISTRADOR MEM/WB (Desmembrado)
    signal reg_mem_wb_alu_res   : std_logic_vector(15 downto 0);
    signal reg_mem_wb_mem_data  : std_logic_vector(15 downto 0);
    signal reg_mem_wb_rd        : integer range 0 to 15;
    signal reg_mem_wb_reg_write : std_logic;
    signal reg_mem_wb_mem_read  : std_logic;
    signal reg_mem_wb_valid     : std_logic;

    -- Sinais WB
    signal wb_write_data : std_logic_vector(15 downto 0);

    -- MEMÓRIA ROM (PROGRAMA)
    signal mem_rom : t_mem_inst := (
        0 => x"010000", -- LDI R1, 0
        1 => x"02000A", -- LDI R2, 10
        2 => x"030001", -- LDI R3, 1
        3 => x"040003", -- LDI R4, 3
        4 => x"501209", -- BEQ R1, R2, 9
        5 => x"111300", -- ADD R1, R1, R3
        6 => x"851002", -- ADDI R5, R1, 2
        7 => x"B63002", -- MULI R6, R3, 2
        8 => x"374600", -- MUL R7, R4, R6
        9 => x"987001", -- SUBI R8, R7, 1
        10=> x"298600", -- SUB R9, R8, R6
        11=> x"70900F", -- SW R9, 15
        12=> x"AA000F", -- LW R10, 15
        13=> x"400004", -- JMP 4
        14=> x"0F00FF", -- LDI R15, 255
        others => x"000000"
    );

begin

    -- ==================== IF STAGE ====================
    if_instr <= mem_rom(to_integer(pc));

    process(pc, id_opcode, id_imm_ext, ex_take_branch, ex_branch_target)
    begin
        if ex_take_branch = '1' then
            pc_next <= ex_branch_target;
        elsif id_opcode = "0100" then -- JMP (decidido no ID)
             pc_next <= unsigned(id_imm_ext(7 downto 0));
        else
             pc_next <= pc + 1;
        end if;
    end process;

    -- ==================== ID STAGE ====================
    -- Decodificação baseada no registrador IF/ID
    id_opcode  <= reg_if_id_instr(23 downto 20);
    id_rd      <= to_integer(unsigned(reg_if_id_instr(19 downto 16)));
    id_rs1     <= to_integer(unsigned(reg_if_id_instr(15 downto 12)));
    id_rs2     <= to_integer(unsigned(reg_if_id_instr(11 downto 8)));
    id_imm_ext <= std_logic_vector(resize(signed(reg_if_id_instr(7 downto 0)), 16));

    -- Leitura dos registradores
    id_op1_val <= registers(id_rs1);
    id_op2_val <= registers(id_rs2);

    -- Unidade de Controle
    process(id_opcode)
    begin
        ctrl_reg_write <= '0'; ctrl_mem_write <= '0'; ctrl_mem_read <= '0';
        ctrl_branch <= '0'; ctrl_jump <= '0';
        case id_opcode is
            when "0000"|"0001"|"0010"|"0011"|"1000"|"1001"|"1011" => 
                ctrl_reg_write <= '1';
            when "1010" => -- LW
                ctrl_reg_write <= '1'; ctrl_mem_read <= '1';
            when "0111" => -- SW
                ctrl_mem_write <= '1';
            when "0101"|"0110" => -- Branch
                ctrl_branch <= '1';
            when "0100" => -- JMP
                ctrl_jump <= '1';
            when others => null;
        end case;
    end process;

    -- ==================== EX STAGE ====================
    -- Unidade de Forwarding
    process(reg_id_ex_rs1, reg_id_ex_rs2, reg_ex_mem_rd, reg_ex_mem_reg_write, reg_mem_wb_rd, reg_mem_wb_reg_write)
    begin
        fwd_a <= "00"; fwd_b <= "00";
        -- Fwd A
        if (reg_ex_mem_reg_write = '1' and reg_ex_mem_rd /= 0 and reg_ex_mem_rd = reg_id_ex_rs1) then
            fwd_a <= "10";
        elsif (reg_mem_wb_reg_write = '1' and reg_mem_wb_rd /= 0 and reg_mem_wb_rd = reg_id_ex_rs1) then
            fwd_a <= "01";
        end if;
        -- Fwd B
        if (reg_ex_mem_reg_write = '1' and reg_ex_mem_rd /= 0 and reg_ex_mem_rd = reg_id_ex_rs2) then
            fwd_b <= "10";
        elsif (reg_mem_wb_reg_write = '1' and reg_mem_wb_rd /= 0 and reg_mem_wb_rd = reg_id_ex_rs2) then
            fwd_b <= "01";
        end if;
    end process;

    -- Muxes de Forwarding
    ex_alu_in_a <= reg_ex_mem_alu_res when fwd_a = "10" else 
                   wb_write_data      when fwd_a = "01" else 
                   reg_id_ex_op1;

    ex_alu_in_b <= reg_ex_mem_alu_res when fwd_b = "10" else 
                   wb_write_data      when fwd_b = "01" else 
                   reg_id_ex_op2;

    -- ULA
    ex_mult_res <= std_logic_vector(signed(ex_alu_in_a) * signed(ex_alu_in_b));

    process(reg_id_ex_alu_op, ex_alu_in_a, ex_alu_in_b, reg_id_ex_imm_ext, ex_mult_res)
        variable op2_tmp : std_logic_vector(15 downto 0);
    begin
        ex_alu_res <= (others => '0');
        ex_take_branch <= '0';
        
        if reg_id_ex_alu_op = "0000" or reg_id_ex_alu_op = "1000" or reg_id_ex_alu_op = "1001" or reg_id_ex_alu_op = "1010" or reg_id_ex_alu_op = "1011" then
            op2_tmp := reg_id_ex_imm_ext;
        else
            op2_tmp := ex_alu_in_b;
        end if;

        case reg_id_ex_alu_op is
            when "0000" => ex_alu_res <= reg_id_ex_imm_ext; -- LDI
            when "0001" => ex_alu_res <= std_logic_vector(signed(ex_alu_in_a) + signed(op2_tmp)); -- ADD
            when "0010" => ex_alu_res <= std_logic_vector(signed(ex_alu_in_a) - signed(op2_tmp)); -- SUB
            when "0011" => ex_alu_res <= ex_mult_res(15 downto 0); -- MUL
            when "1000" => ex_alu_res <= std_logic_vector(signed(ex_alu_in_a) + signed(op2_tmp)); -- ADDI
            when "1001" => ex_alu_res <= std_logic_vector(signed(ex_alu_in_a) - signed(op2_tmp)); -- SUBI
            when "1010" => ex_alu_res <= reg_id_ex_imm_ext; -- LW Addr
            when "0111" => ex_alu_res <= reg_id_ex_imm_ext; -- SW Addr
            when "1011" => ex_alu_res <= std_logic_vector(resize(signed(ex_alu_in_a) * signed(reg_id_ex_imm_ext), 16)); -- MULI
            when "0101" => if ex_alu_in_a = ex_alu_in_b then ex_take_branch <= '1'; end if; -- BEQ
            when "0110" => if ex_alu_in_a /= ex_alu_in_b then ex_take_branch <= '1'; end if; -- BNE
            when others => null;
        end case;
    end process;
    
    ex_branch_target <= reg_id_ex_pc + 1 + unsigned(reg_id_ex_imm_ext(7 downto 0));

    -- ==================== MEM STAGE ====================
    mem_read_data <= ram_data(to_integer(unsigned(reg_ex_mem_alu_res(7 downto 0)))) when reg_ex_mem_mem_read = '1' else (others => '0');

    -- ==================== WB STAGE ====================
    wb_write_data <= reg_mem_wb_mem_data when reg_mem_wb_mem_read = '1' else reg_mem_wb_alu_res;

    -- ==================== PIPELINE REGISTERS UPDATE ====================
    process(clock, reset)
    begin
        if reset = '1' then
            pc <= (others => '0');
            -- Reset Individual de Sinais (Mais seguro)
            reg_if_id_pc <= (others => '0'); reg_if_id_instr <= (others => '0'); reg_if_id_valid <= '0';
            
            reg_id_ex_pc <= (others => '0'); reg_id_ex_op1 <= (others => '0'); reg_id_ex_op2 <= (others => '0');
            reg_id_ex_imm_ext <= (others => '0'); reg_id_ex_rs1 <= 0; reg_id_ex_rs2 <= 0; reg_id_ex_rd <= 0;
            reg_id_ex_reg_write <= '0'; reg_id_ex_mem_write <= '0'; reg_id_ex_mem_read <= '0';
            reg_id_ex_alu_op <= (others => '0'); reg_id_ex_valid <= '0';

            reg_ex_mem_alu_res <= (others => '0'); reg_ex_mem_write_data <= (others => '0');
            reg_ex_mem_rd <= 0; reg_ex_mem_reg_write <= '0'; reg_ex_mem_mem_write <= '0';
            reg_ex_mem_mem_read <= '0'; reg_ex_mem_valid <= '0';

            reg_mem_wb_alu_res <= (others => '0'); reg_mem_wb_mem_data <= (others => '0');
            reg_mem_wb_rd <= 0; reg_mem_wb_reg_write <= '0'; reg_mem_wb_mem_read <= '0'; reg_mem_wb_valid <= '0';

            registers <= (others => (others => '0'));

        elsif rising_edge(clock) then
            -- PC
            pc <= pc_next;

            -- IF/ID Register
            if ex_take_branch = '1' or id_opcode = "0100" then
                reg_if_id_valid <= '0';
                reg_if_id_instr <= (others => '0');
            else
                reg_if_id_pc <= pc;
                reg_if_id_instr <= if_instr;
                reg_if_id_valid <= '1';
            end if;

            -- ID/EX Register
            if ex_take_branch = '1' then
                reg_id_ex_valid <= '0'; reg_id_ex_reg_write <= '0'; reg_id_ex_mem_write <= '0';
            else
                reg_id_ex_pc <= reg_if_id_pc;
                reg_id_ex_op1 <= id_op1_val;
                reg_id_ex_op2 <= id_op2_val;
                reg_id_ex_imm_ext <= id_imm_ext;
                reg_id_ex_rs1 <= id_rs1;
                reg_id_ex_rs2 <= id_rs2;
                reg_id_ex_rd <= id_rd;
                reg_id_ex_reg_write <= ctrl_reg_write;
                reg_id_ex_mem_write <= ctrl_mem_write;
                reg_id_ex_mem_read <= ctrl_mem_read;
                reg_id_ex_alu_op <= id_opcode;
                reg_id_ex_valid <= reg_if_id_valid;
            end if;

            -- EX/MEM Register
            reg_ex_mem_alu_res <= ex_alu_res;
            reg_ex_mem_write_data <= ex_alu_in_a; -- Forwarded Value for Store
            reg_ex_mem_rd <= reg_id_ex_rd;
            reg_ex_mem_reg_write <= reg_id_ex_reg_write;
            reg_ex_mem_mem_write <= reg_id_ex_mem_write;
            reg_ex_mem_mem_read <= reg_id_ex_mem_read;
            reg_ex_mem_valid <= reg_id_ex_valid;

            -- Memoria Escrita (Síncrona)
            if reg_id_ex_mem_write = '1' and reg_id_ex_valid = '1' then
                ram_data(to_integer(unsigned(reg_id_ex_imm_ext(7 downto 0)))) <= ex_alu_in_a;
            end if;

            -- MEM/WB Register
            reg_mem_wb_alu_res <= reg_ex_mem_alu_res;
            reg_mem_wb_mem_data <= mem_read_data;
            reg_mem_wb_rd <= reg_ex_mem_rd;
            reg_mem_wb_reg_write <= reg_ex_mem_reg_write;
            reg_mem_wb_mem_read <= reg_ex_mem_mem_read;
            reg_mem_wb_valid <= reg_ex_mem_valid;

            -- Write Back
            if reg_mem_wb_reg_write = '1' and reg_mem_wb_valid = '1' and reg_mem_wb_rd /= 0 then
                registers(reg_mem_wb_rd) <= wb_write_data;
            end if;
        end if;
    end process;

    -- Saídas de Debug
    debug_pc      <= std_logic_vector(reg_if_id_pc);
    debug_instr   <= reg_if_id_instr;
    debug_alu_res <= wb_write_data;
    debug_op1     <= id_op1_val;
    debug_op2     <= id_op2_val;

end pipeline;