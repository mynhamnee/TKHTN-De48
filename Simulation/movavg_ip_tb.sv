`timescale 1ns / 1ps
import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module movavg_ip_tb;
    localparam xil_axi_ulong BASE = 32'hC0000000;
    bit aclk = 0;
    bit aresetn = 0;
    xil_axi_prot_t prot = 0;
    design_1_axi_vip_0_0_mst_t master_agent;

    always #5ns aclk = ~aclk;

    design_1_wrapper dut (.aclk_0(aclk), .aresetn_0(aresetn));

    task automatic write_reg(input bit [31:0] offset, input bit [31:0] value);
        xil_axi_resp_t resp;
        master_agent.AXI4LITE_WRITE_BURST(BASE + offset, prot, value, resp);
        if (resp !== XIL_AXI_RESP_OKAY)
            $fatal(1, "AXI write response %h at offset %h", resp, offset);
    endtask

    task automatic check_read(input bit [31:0] offset, input bit [31:0] expected);
        xil_axi_resp_t resp;
        bit [31:0] value;
        master_agent.AXI4LITE_READ_BURST(BASE + offset, prot, value, resp);
        if (resp !== XIL_AXI_RESP_OKAY || value !== expected)
            $fatal(1, "Offset %h: expected %h, got %h, resp %h",
                   offset, expected, value, resp);
    endtask

    initial begin
        master_agent = new("master vip agent", dut.design_1_i.axi_vip_0.inst.IF);
        master_agent.start_master();
        repeat (20) @(negedge aclk);
        aresetn = 1;
        repeat (5) @(negedge aclk);

        check_read('h0, 0);
        check_read('hC, 0);
        for (int i = 1; i <= 9; i++) begin
            write_reg('h4, 10 * i);
            if (i < 8) begin
                check_read('hC, i << 8);
                check_read('h8, 0);
            end else begin
                check_read('hC, 'h0801);
                check_read('h8, 10 * i - 35);
            end
        end
        $display("PASS: N=8, average 45 then 55");

        write_reg('h0, 1);
        check_read('h0, 1);
        check_read('hC, 0);
        check_read('h8, 0);
        for (int i = 1; i <= 17; i++) begin
            write_reg('h4, 10 * i);
            if (i >= 16) begin
                check_read('hC, 'h1001);
                check_read('h8, 10 * i - 75);
            end
        end
        $display("PASS: N=16, average 85 then 95");

        write_reg('h0, 3);
        check_read('h0, 1);
        check_read('hC, 0);
        check_read('h8, 0);
        for (int i = 0; i < 16; i++)
            write_reg('h4, 32'h0000FFFF);
        check_read('hC, 'h1001);
        check_read('h8, 32'hFFFFFFFF);
        $display("PASS: clear, repeated writes and signed result");
        $display("PASS: ALL MOVAVG AXI VIP TESTS");
        $finish;
    end

    initial begin
        #100us;
        $fatal(1, "AXI VIP test timed out");
    end
endmodule
