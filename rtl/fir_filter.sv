`timescale 1ns/1ps
`default_nettype none

module fir_filter (
    input  logic                    clk,
    input  logic                    rst_n,

    input  logic                    in_valid,
    output logic                    in_ready,
    input  logic signed [15:0]      in_data,

    output logic                    out_valid,
    input  logic                    out_ready,
    output logic signed [15:0]      out_data
);

    localparam int NUM_TAPS = 8;

    // --------------------------------------------------
    // Coefficients: signed Q1.15
    // --------------------------------------------------

    function automatic logic signed [15:0] coefficient(
        input integer index
    );
        case (index)
            0: coefficient = 16'sd287;
            1: coefficient = 16'sd1571;
            2: coefficient = 16'sd5375;
            3: coefficient = 16'sd9151;
            4: coefficient = 16'sd9151;
            5: coefficient = 16'sd5375;
            6: coefficient = 16'sd1571;
            7: coefficient = 16'sd287;
            default: coefficient = 16'sd0;
        endcase
    endfunction

    // --------------------------------------------------
    // Explicit 16x16 -> 32-bit signed multiplication
    // --------------------------------------------------

    function automatic logic signed [31:0] multiply(
        input logic signed [15:0] a,
        input logic signed [15:0] b
    );

        logic signed [31:0] a_ext;
        logic signed [31:0] b_ext;

        begin
            a_ext = {{16{a[15]}}, a};
            b_ext = {{16{b[15]}}, b};

            multiply = a_ext * b_ext;
        end

    endfunction

    // --------------------------------------------------
    // Fixed-point rounding and saturation
    // Q30 -> Q15
    // --------------------------------------------------

    function automatic logic signed [15:0] quantize(
        input logic signed [39:0] accumulator
    );

        logic signed [40:0] extended_acc;
        logic signed [40:0] magnitude;
        logic signed [40:0] rounded;

        begin

            extended_acc = {accumulator[39], accumulator};

            if (extended_acc >= 0) begin

                rounded =
                    (extended_acc + 41'sd16384) >>> 15;

            end else begin

                magnitude = -extended_acc;

                rounded =
                    -((magnitude + 41'sd16384) >>> 15);

            end

            if (rounded > 41'sd32767) begin

                quantize = 16'sh7FFF;

            end else if (rounded < -41'sd32768) begin

                quantize = 16'sh8000;

            end else begin

                quantize = rounded[15:0];

            end

        end

    endfunction

    // --------------------------------------------------
    // Sample history
    // --------------------------------------------------

    logic signed [15:0] history [0:NUM_TAPS-1];

    // --------------------------------------------------
    // Pipeline stage 1: multipliers
    // --------------------------------------------------

    logic signed [31:0] products [0:NUM_TAPS-1];

    logic s1_valid;
    logic s1_ready;

    // --------------------------------------------------
    // Pipeline stage 2: balanced adder tree
    // --------------------------------------------------

    logic signed [32:0] pair_sum [0:3];
    logic signed [33:0] quad_sum [0:1];
    logic signed [34:0] total_sum;

    logic signed [39:0] s2_accumulator;

    logic s2_valid;
    logic s2_ready;

    // --------------------------------------------------
    // Pipeline stage 3: output quantization
    // --------------------------------------------------

    logic s3_valid;
    logic s3_ready;

    logic signed [15:0] s3_data;

    // --------------------------------------------------
    // Ready propagation
    // --------------------------------------------------

    assign s3_ready = !s3_valid || out_ready;
    assign s2_ready = !s2_valid || s3_ready;
    assign s1_ready = !s1_valid || s2_ready;

    assign in_ready = s1_ready;

    assign out_valid = s3_valid;
    assign out_data = s3_data;

    // --------------------------------------------------
    // Combinational balanced adder tree
    // --------------------------------------------------

    always_comb begin

        pair_sum[0] =
            $signed({products[0][31], products[0]}) +
            $signed({products[1][31], products[1]});

        pair_sum[1] =
            $signed({products[2][31], products[2]}) +
            $signed({products[3][31], products[3]});

        pair_sum[2] =
            $signed({products[4][31], products[4]}) +
            $signed({products[5][31], products[5]});

        pair_sum[3] =
            $signed({products[6][31], products[6]}) +
            $signed({products[7][31], products[7]});

        quad_sum[0] =
            $signed({pair_sum[0][32], pair_sum[0]}) +
            $signed({pair_sum[1][32], pair_sum[1]});

        quad_sum[1] =
            $signed({pair_sum[2][32], pair_sum[2]}) +
            $signed({pair_sum[3][32], pair_sum[3]});

        total_sum =
            $signed({quad_sum[0][33], quad_sum[0]}) +
            $signed({quad_sum[1][33], quad_sum[1]});

    end

    // --------------------------------------------------
    // Sequential pipeline
    // Synchronous active-low reset
    // --------------------------------------------------

    always_ff @(posedge clk) begin

        if (!rst_n) begin

            s1_valid <= 1'b0;
            s2_valid <= 1'b0;
            s3_valid <= 1'b0;

            s2_accumulator <= '0;
            s3_data <= '0;

            for (int k = 0; k < NUM_TAPS; k++) begin
                history[k] <= '0;
                products[k] <= '0;
            end

        end else begin

            // Stage 3: output
            if (s3_ready) begin

                s3_valid <= s2_valid;

                if (s2_valid) begin
                    s3_data <= quantize(s2_accumulator);
                end

            end

            // Stage 2: adder tree
            if (s2_ready) begin

                s2_valid <= s1_valid;

                if (s1_valid) begin
                    s2_accumulator <=
                        {{5{total_sum[34]}}, total_sum};
                end

            end

            // Stage 1: input and multiplication
            if (s1_ready) begin

                s1_valid <= in_valid;

                if (in_valid) begin

                    for (int k = 0; k < NUM_TAPS; k++) begin

                        if (k == 0) begin

                            products[k] <=
                                multiply(in_data, coefficient(k));

                        end else begin

                            products[k] <=
                                multiply(history[k-1], coefficient(k));

                        end

                    end

                    // Shift history only when input is accepted
                    for (int k = NUM_TAPS-1; k > 0; k--) begin
                        history[k] <= history[k-1];
                    end

                    history[0] <= in_data;

                end

            end

        end

    end

endmodule

`default_nettype wire
