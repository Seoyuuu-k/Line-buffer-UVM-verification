import "DPI-C" context function int unsigned addFunc(int unsigned a, int unsigned b);

`uvm_analysis_imp_decl(_in_lb_ro)
`uvm_analysis_imp_decl(_out_lb_ro)

class lb_ro_sb_c extends uvm_scoreboard;
    `uvm_component_utils(lb_ro_sb_c)

   typedef struct packed {
    bit [`RGB_WIDTH-1:0] r;
    bit [`RGB_WIDTH-1:0] g;
    bit [`RGB_WIDTH-1:0] b;
  } rgb_t;


    uvm_analysis_imp_in_lb_ro#(lb_ro_mon_pkt_c, lb_ro_sb_c) in_lb_ro_imp_port;
  uvm_analysis_imp_out_lb_ro#(lb_ro_mon_pkt_c, lb_ro_sb_c) out_lb_ro_imp_port;

    int match_cnt;
    int mismatch_cnt;
    bit cfg_valid;
    bit cfg_bypass;
    bit [9:0] cfg_offset;
    bit [5:0] cfg_hact;

    rgb_t in_rgb_q[$];
    rgb_t out_rgb_q[$];

   localparam int unsigned MAXRGB = (int'(1) << `RGB_WIDTH) - 1;


    function new(string name, uvm_component parent);
        super.new(name, parent);
        in_lb_ro_imp_port  = new("in_lb_ro_imp_port", this);
        out_lb_ro_imp_port = new("out_lb_ro_imp_port", this);
    endfunction

  
  function automatic bit [`RGB_WIDTH-1:0]clamp_rgb(input int unsigned v);
    return (v > MAXRGB)
           ? MAXRGB[`RGB_WIDTH-1:0]
           : v[`RGB_WIDTH-1:0];
  endfunction

    function automatic rgb_t apply_offset_clamp(input rgb_t in_rgb,
                         input bit bypass, input bit [9:0] offset);
        rgb_t exp;
        int unsigned sum_r, sum_g, sum_b;

        if (bypass) begin
            exp = in_rgb;
        end else begin
            sum_r = addFunc(in_rgb.r, offset);
            sum_g = addFunc(in_rgb.g, offset);
            sum_b = addFunc(in_rgb.b, offset);
            exp.r = clamp_rgb(sum_r);
            exp.g = clamp_rgb(sum_g);
            exp.b = clamp_rgb(sum_b);
        end
        return exp;
    endfunction

    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);
        cfg_valid = 0;
        in_rgb_q.delete();
        out_rgb_q.delete();
        match_cnt = 0;
        mismatch_cnt = 0;
        fork
          compare_data();
        join_none
    endtask

    virtual task compare_data();
        rgb_t in_rgb, out_rgb, exp_rgb;
        forever begin
            wait(cfg_valid);
            wait(in_rgb_q.size() > 0 && out_rgb_q.size() > 0);

            in_rgb  = in_rgb_q.pop_front();
            out_rgb = out_rgb_q.pop_front();

            exp_rgb = apply_offset_clamp(in_rgb, cfg_bypass, cfg_offset);

            if (out_rgb == exp_rgb) begin
                match_cnt++;
              `uvm_info(get_type_name(), 
                        $sformatf("[PASS] Expected{R:%0h, G:%0h, B:%0h} == Actual:{R:%0h, G:%0h, B:%0h}", 
                    exp_rgb.r, exp_rgb.g, exp_rgb.b, 
                              out_rgb.r, out_rgb.g, out_rgb.b), UVM_LOW)
            end else begin
                mismatch_cnt++;
              `uvm_error(get_type_name(), 
                    $sformatf("\n==================================================\n[FAIL] Data Mismatch Detected!\n--------------------------------------------------\n[INPUT ] R:0x%02h G:0x%02h B:0x%02h (Offset: %0d, Bypass: %0d)\n[Expected] R:0x%02h G:0x%02h B:0x%02h (Expected Data)\n[ACTUAL] R:0x%02h G:0x%02h B:0x%02h (DUT Output)\n==================================================",
                    in_rgb.r, in_rgb.g, in_rgb.b, cfg_offset, cfg_bypass,
                    exp_rgb.r, exp_rgb.g, exp_rgb.b,
                    out_rgb.r, out_rgb.g, out_rgb.b))
            end
        end
    endtask

    virtual function void write_in_lb_ro(lb_ro_mon_pkt_c pkt);
        if (!cfg_valid) begin
            cfg_bypass = pkt.i_bypass;
            cfg_offset = pkt.i_offset_val;
            cfg_hact   = pkt.i_hact;
            cfg_valid  = 1'b1;
            `uvm_info(get_type_name(), $sformatf("CFG LATCH: Bypass=%0d, Offset=%0d", cfg_bypass, cfg_offset), UVM_LOW)
        end
      
        begin
            rgb_t t;
            t.r = pkt.i_r_data; t.g = pkt.i_g_data; t.b = pkt.i_b_data;
            in_rgb_q.push_back(t);
        end
    endfunction

    virtual function void write_out_lb_ro(lb_ro_mon_pkt_c pkt);
            rgb_t t;
            t.r = pkt.o_r_data; t.g = pkt.o_g_data; t.b = pkt.o_b_data;
            out_rgb_q.push_back(t);
    endfunction
    
  
   virtual function void report_phase(uvm_phase phase);
  super.report_phase(phase);

     // 남은 큐있으면 비교 제대로 X
  if (in_rgb_q.size() != 0 || out_rgb_q.size() != 0) begin
    `uvm_error(get_type_name(),
      $sformatf("Queues not drained: in_rgb_q=%0d, out_rgb_q=%0d",
                in_rgb_q.size(), out_rgb_q.size()))
  end
  `uvm_info(get_type_name(), "##########################", UVM_LOW)
  `uvm_info(get_type_name(), "##### COMPARE RESULT #####", UVM_LOW)
  `uvm_info(get_type_name(), "##########################", UVM_LOW)
  `uvm_info(get_type_name(), $sformatf("     MATCH COUNT = %0d    ", match_cnt), UVM_LOW)
  `uvm_info(get_type_name(), $sformatf("  MISMATCH COUNT = %0d    ", mismatch_cnt), UVM_LOW)
  `uvm_info(get_type_name(), "##########################", UVM_LOW)
endfunction : report_phase

endclass