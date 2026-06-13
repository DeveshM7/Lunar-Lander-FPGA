`default_nettype none
// Empty top module

module top (
  // I/O ports
  input  logic hz100, reset,
  input  logic [20:0] pb,
  output logic [7:0] left, right,
         ss7, ss6, ss5, ss4, ss3, ss2, ss1, ss0,
  output logic red, green, blue,

  // UART ports
  output logic [7:0] txdata,
  input  logic [7:0] rxdata,
  output logic txclk, rxclk,
  input  logic txready, rxready
);

  // Your code goes here...
  lunarlander ll (
    .hz100(hz100), .reset(reset), .in(pb[19:0]), 
    .red(red), .green(green),                       // for crashed/landed
    .ss0(ss0), .ss1(ss1), .ss2(ss2), .ss3(ss3),     // for values
    .ss5(ss5), .ss6(ss6), .ss7(ss7)                 // for display message
);
  
endmodule

// Add more modules below...

module lunarlander #(
  parameter [15:0] FUEL = 16'h800,
  parameter [15:0] ALTITUDE = 16'h4500,
  parameter [15:0] VELOCITY = 16'h0,
  parameter [15:0] THRUST = 16'h5,
  parameter [15:0] GRAVITY = 16'h5
)(
  input logic hz100, reset,
  input logic [19:0] in,
  output logic [7:0]  ss7, ss6, ss5, ss3, ss2, ss1, ss0,
  output logic red, green
);

  logic clk;
  clock_psc u_psc (.clk(hz100), .rst(reset), .lim(8'd24), .hzX(clk));

  logic keyclk;
  logic [4:0] keyout;

  keysync u_keysync (.clk(hz100), .rst(reset), .keyin(in), .keyout(keyout), .keyclk(keyclk));

  logic [15:0] thrust_n;
  always_ff @(posedge keyclk, posedge reset) begin
    if (reset)
      thrust_n <= {12'b0, THRUST[3:0]};
    else if (keyout[4] == 1'b0)
      thrust_n <= {12'b0, keyout[3:0]};
  end

  logic [3:0] disp_ctrl;
  assign disp_ctrl = {(keyout == 5'd19), (keyout == 5'd18), (keyout == 5'd17), (keyout == 5'd16)};

  logic wen, land, crash;
  logic [15:0] alt, vel, fuel, thrust;
  logic [15:0] alt_n, vel_n, fuel_n;

  ll_memory #(.ALTITUDE(ALTITUDE), .VELOCITY(VELOCITY), .FUEL(FUEL), .THRUST(THRUST))
  u_mem (.clk(clk), .rst(reset), .wen(wen), .alt_n(alt_n), .vel_n(vel_n), .fuel_n(fuel_n),
    .thrust_n (thrust_n), .alt(alt), .vel(vel), .fuel(fuel), .thrust(thrust));

  ll_control u_control (.clk(clk), .rst(reset), .alt(alt), .vel(vel), .land(land), .crash(crash), .wen(wen));

  ll_alu #(.GRAVITY(GRAVITY)) 
  u_alu (.alt(alt), .vel(vel), .fuel(fuel), .thrust(thrust), .alt_n(alt_n), .vel_n(vel_n), .fuel_n(fuel_n));

  ll_display u_disp (.clk(keyclk), .rst(reset), .land(land), .crash(crash), .disp_ctrl(disp_ctrl),
    .alt(alt), .vel(vel), .fuel(fuel), .thrust(thrust), .ss7(ss7), .ss6(ss6), .ss5(ss5), .ss3(ss3),
    .ss2(ss2), .ss1(ss1), .ss0(ss0), .red(red), .green(green));

endmodule

module ll_display (
  input  logic clk, rst, land, crash,
  input  logic [3:0]  disp_ctrl,
  input  logic [15:0] alt, vel, fuel, thrust,
  output logic [7:0]  ss7, ss6, ss5, ss3, ss2, ss1, ss0,
  output logic red, green
);

  logic [1:0] mode;

  always_ff @ (posedge clk, posedge rst) begin
    if (rst) 
      mode <= 2'b00;
    else begin
      case (disp_ctrl)
        4'b1000: mode <= 2'b00;
        4'b0100: mode <= 2'b01;
        4'b0010: mode <= 2'b10;
        4'b0001: mode <= 2'b11;
        default: mode <= mode;
      endcase
    end
  end
  
  logic vel_neg;
  logic [15:0] val, mag;
  
  bcdaddsub4 neg_vel(.a(16'h0), .b(vel), .op(1'b1), .s(mag));
  assign vel_neg = vel[15];

  always_comb begin
    casez ({mode, vel_neg})
      {2'b00, 1'b?}: val = alt;
      {2'b01, 1'b0}: val = vel;
      {2'b01, 1'b1}: val = mag;
      {2'b10, 1'b?}: val = fuel;
      {2'b11, 1'b?}: val = thrust;
      default: val = alt;
    endcase
  end

  logic [3:0] d3, d2, d1, d0;
  always_comb begin
    d3 = val[15:12]; 
    d2 = val[11:8];
    d1 = val[7:4];   
    d0 = val[3:0];
  end

  logic en3, en2, en1, en0;
  always_comb begin
    en3 = (d3 != 0);
    en2 = en3 || (d2 != 0);
    en1 = en2 || (d1 != 0);
    en0 = 1;
  end

  logic [6:0] seg3, seg2, seg1, seg0;
  ssdec u3(.in(d3), .enable(en3), .out(seg3));
  ssdec u2(.in(d2), .enable(en2), .out(seg2));
  ssdec u1(.in(d1), .enable(en1), .out(seg1));
  ssdec u0(.in(d0), .enable(en0), .out(seg0));

  assign ss0 = {1'b0, seg0[6:0]};
  assign ss1 = {1'b0, seg1[6:0]};
  assign ss2 = {1'b0, seg2[6:0]};
  always_comb begin
    if (mode == 2'b01 && vel_neg)
      ss3 = 8'b01000000;
    else
      ss3 = {1'b0, seg3[6:0]};
  end

  always_comb begin
    case (mode)
      2'b00: {ss7,ss6,ss5} = 24'b01110111_00111000_01111000;
      2'b01: {ss7,ss6,ss5} = 24'b00111110_01111001_00111000;
      2'b10: {ss7,ss6,ss5} = 24'b01101111_01110111_01101101;
      2'b11: {ss7,ss6,ss5} = 24'b01111000_01110110_01010000;
      default: {ss7,ss6,ss5} = 24'b01110111_00111000_01111000;
    endcase
  end

  assign red = crash;
  assign green = land;

endmodule


module ssdec (input logic [3:0] in,
              input logic enable,
              output logic [6:0] out);

      logic [6:0] SEG7[15:0];
      
      assign SEG7[4'h0] = 7'b0111111;
      assign SEG7[4'h1] = 7'b0000110;
      assign SEG7[4'h2] = 7'b1011011;
      assign SEG7[4'h3] = 7'b1001111;
      assign SEG7[4'h4] = 7'b1100110;
      assign SEG7[4'h5] = 7'b1101101;
      assign SEG7[4'h6] = 7'b1111101;
      assign SEG7[4'h7] = 7'b0000111;
      assign SEG7[4'h8] = 7'b1111111;
      assign SEG7[4'h9] = 7'b1100111;
      assign SEG7[4'ha] = 7'b1110111;
      assign SEG7[4'hb] = 7'b1111100;
      assign SEG7[4'hc] = 7'b0111001;
      assign SEG7[4'hd] = 7'b1011110;
      assign SEG7[4'he] = 7'b1111001;
      assign SEG7[4'hf] = 7'b1110001;
      
      assign out = enable == 1'b1 ? SEG7[in] : 7'b0000000;

endmodule

module bcdaddsub4 (
  input logic [15:0] a, b,
  input logic op,
  output logic [15:0] s
);
  logic [3:0] b9_0, b9_1, b9_2, b9_3;
  
  bcd9comp1 c0(.in(b[3:0]), .out(b9_0));
  bcd9comp1 c1(.in(b[7:4]), .out(b9_1));
  bcd9comp1 c2(.in(b[11:8]), .out(b9_2));
  bcd9comp1 c3(.in(b[15:12]), .out(b9_3));
  
  logic [15:0] b_sel;
  
  assign b_sel[3:0] = op ? b9_0 : b[3:0];
  assign b_sel[7:4] = op ? b9_1 : b[7:4];
  assign b_sel[11:8] = op ? b9_2 : b[11:8];
  assign b_sel[15:12] = op ? b9_3 : b[15:12];
  
  bcdadd4 adder(.a(a), .b(b_sel), .ci(op), .s(s), .co());
  
endmodule

module bcd9comp1 (
  input  logic [3:0] in,
  output logic [3:0] out
);

  always_comb begin
    case (in)
      4'd0: out = 4'd9;
      4'd1: out = 4'd8;
      4'd2: out = 4'd7;
      4'd3: out = 4'd6;
      4'd4: out = 4'd5;
      4'd5: out = 4'd4;
      4'd6: out = 4'd3;
      4'd7: out = 4'd2;
      4'd8: out = 4'd1;
      4'd9: out = 4'd0;
      default: out = 4'd0;
    endcase
  end

endmodule

module bcdadd4(
  input logic [15:0] a, b,
  input logic ci,
  output logic co,
  output logic [15:0] s
);
  logic c1, c2, c3;
  
  bcdadd1 dig0 (.a(a[3:0]), .b(b[3:0]), .ci(ci), .s (s[3:0]), .co(c1));
  bcdadd1 dig1 (.a(a[7:4]), .b(b[7:4]), .ci(c1), .s (s[7:4]), .co(c2));
  bcdadd1 dig2 (.a(a[11:8]), .b(b[11:8]), .ci(c2), .s (s[11:8]), .co(c3));
  bcdadd1 dig3 (.a(a[15:12]), .b(b[15:12]), .ci(c3), .s (s[15:12]), .co(co));

endmodule


module bcdadd1 (
  input logic [3:0] a, b,
  input logic ci,
  output logic [3:0] s,
  output logic co
);

  logic [3:0] sum4;
  logic carry4;
  fa4 fa1(.a(a), .b(b), .ci(ci), .s(sum4), .co(carry4));
  
  logic correction;
  assign correction = carry4 | (sum4[3] & sum4[2]) | (sum4[3] & sum4[1]);
  
  logic [3:0] corr_val;
  assign corr_val = correction ? 4'b0110 : 4'b0000;
  logic cout_ignore;
  assign co = correction;
  
  fa4 fa2 (.a(corr_val), .b(sum4), .ci(1'b0), .s(s), .co(cout_ignore));
endmodule


module fa4 (
  input logic [3:0] a, b,
  input logic ci,
  output logic [3:0] s,
  output logic co
);

  logic c1, c2, c3;
  fa f0 (.a(a[0]), .b(b[0]), .ci(ci), .s(s[0]), .co(c1));
  fa f1 (.a(a[1]), .b(b[1]), .ci(c1), .s(s[1]), .co(c2));
  fa f2 (.a(a[2]), .b(b[2]), .ci(c2), .s(s[2]), .co(c3));
  fa f3 (.a(a[3]), .b(b[3]), .ci(c3), .s(s[3]), .co(co));

endmodule


module fa (
  input logic a, b, ci,
  output logic s, co
);

  assign s = a ^ b ^ ci;
  assign co = (a&b) | (a&ci) | (b&ci);
endmodule


module ll_memory #(
  parameter [15:0] ALTITUDE = 16'h4500,
  parameter [15:0] VELOCITY = 16'h0000,
  parameter [15:0] FUEL     = 16'h0800,
  parameter [15:0] THRUST   = 16'h0005
)(
  input  logic clk, rst, wen,
  input  logic [15:0] alt_n, vel_n, fuel_n, thrust_n, 
  output logic [15:0] alt, vel, fuel, thrust
);

  always_ff @(posedge clk or posedge rst) begin
    if (rst) begin
      alt    <= ALTITUDE;
      vel    <= VELOCITY;
      fuel   <= FUEL;
      thrust <= THRUST;
    end 
    else if (wen) begin
      alt    <= alt_n;
      vel    <= vel_n;
      fuel   <= fuel_n;
      thrust <= thrust_n;
    end
  end

endmodule

module ll_alu #(
  parameter [15:0] GRAVITY = 16'h5
)(
  input logic [15:0] alt, vel, fuel, thrust,
  output logic [15:0] alt_n, vel_n, fuel_n
);
  
  logic [15:0] alt_c, vel_temp1, vel_add, vel_c, fuel_c;
  logic fuel_empty;
  
  bcdaddsub4 u_alt (.a(alt), .b(vel), .op(1'b0), .s(alt_c));
  bcdaddsub4 u_vel_grav (.a(vel), .b(GRAVITY), .op(1'b1), .s(vel_temp1));
  bcdaddsub4 u_vel_thrust (.a(vel_temp1), .b(thrust), .op(1'b0), .s(vel_add));
  bcdaddsub4 u_fuel (.a(fuel), .b(thrust), .op(1'b1), .s(fuel_c));
  
  always_comb begin
    fuel_empty = (fuel == 16'h0);
    
    if (fuel_empty)
      vel_c = vel_temp1;
    else
      vel_c = vel_add;
      
    
    if ((alt_c == 16'h0) || (alt_c[15])) begin
      alt_n = 16'h0;
      vel_n = 16'h0;
    end
    else begin
      alt_n = alt_c;
      vel_n = vel_c;
    end
    
    if ((fuel_c == 16'h0) || fuel_c[15])
      fuel_n = 16'h0;
    else
      fuel_n = fuel_c;
  end

endmodule


module ll_control(
  input logic clk, rst,
  input logic [15:0] alt, vel,
  output logic land, crash, wen
);

  logic [15:0] altpvel;
  logic reached_gnd, crash_next, land_next, wen_next;

  bcdaddsub4 u_alt_vel (.a(alt), .b(vel), .op(1'b0), .s(altpvel));

  always_comb begin
    reached_gnd = (altpvel == 16'h0000) || altpvel[15];
    crash_next = reached_gnd && vel[15] && (vel < 16'h9970);
    land_next = reached_gnd && ~crash_next;
    wen_next = ~land_next && ~crash_next;
  end
  
  //logic delay;

  always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
      crash <= 1'b0;
      land  <= 1'b0;
      //delay <= 1'b0;
      wen   <= 1'b0;
    end else begin
      crash <= crash_next || crash;
      land  <= (land_next && ~crash) || land;
      //delay <= wen_next;
      wen   <= wen_next;
    end
  end

endmodule

module clock_psc (
  input logic clk, rst,
  input logic [7:0] lim,
  output logic hzX
);

  logic [7:0] counter;
  logic hzX_reg;

  always_ff @ (posedge clk, posedge rst) begin
    if (rst) begin
      counter <= 8'd0;
      hzX_reg <= 1'b0;
    end
    else if (lim != 8'd0) begin
      if (counter == lim) begin
        counter <= 8'd0;
        hzX_reg <= ~hzX_reg;
      end
      else begin
        counter <= counter + 8'd1;
      end
    end
  end
  
  assign hzX = (rst == 1) ? 1'b0 : 
    (lim == 0) ? clk : hzX_reg;

endmodule

module keysync (
  input logic clk, rst,
  input logic [19:0] keyin,
  output logic [4:0] keyout,
  output logic keyclk
);
    logic raw_strobe;
    assign raw_strobe = |keyin;
    
    always_comb begin
        keyout[0] = |{ keyin[1],  keyin[3],  keyin[5],  keyin[7],
                        keyin[9],  keyin[11], keyin[13], keyin[15],
                        keyin[17], keyin[19] };
        keyout[1] = |{ keyin[2],  keyin[3],  keyin[6],  keyin[7],
                        keyin[10], keyin[11], keyin[14], keyin[15],
                        keyin[18], keyin[19] };
        keyout[2] = |{ keyin[4],  keyin[5],  keyin[6],  keyin[7],
                        keyin[12], keyin[13], keyin[14], keyin[15] };
        keyout[3] = |{ keyin[8],  keyin[9],  keyin[10], keyin[11],
                        keyin[12], keyin[13], keyin[14], keyin[15] };
        keyout[4] = |{ keyin[16], keyin[17], keyin[18], keyin[19] };
    end
    
    logic delayed;
    
    always_ff @ (posedge clk or posedge rst) begin
      if (rst) begin
        delayed <= 1'b0;
        keyclk <= 1'b0;
      end
      else begin
        delayed <= raw_strobe;
        keyclk <= delayed;
      end
    end
endmodule  