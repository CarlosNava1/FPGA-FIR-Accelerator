
`timescale 1ns/1ps
`default_nettype none

module tb_fir_filter;

    logic clk = 0;
    logic rst_n = 0;

    logic in_valid = 0;
    logic in_ready;
    logic signed [15:0] in_data = 0;

    logic out_valid;
    logic out_ready = 1;
    logic signed [15:0] out_data;

    localparam int NUM_TAPS = 8;
    localparam int MAX_TESTS = 256;

    logic signed [15:0] history [0:NUM_TAPS-1];
    logic signed [15:0] expected [0:MAX_TESTS-1];

    integer write_idx = 0;
    integer read_idx = 0;
    integer errors = 0;

    integer i;

    // Backpressure control
    integer stress_cycle = 0;
    logic stress_mode = 0;

    fir_filter dut (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(in_valid),
        .in_ready(in_ready),
        .in_data(in_data),
        .out_valid(out_valid),
        .out_ready(out_ready),
        .out_data(out_data)
    );

    always #5 clk = ~clk;

    // Deterministic backpressure pattern.
    always @(negedge clk) begin
        if (rst_n && stress_mode) begin
            stress_cycle = stress_cycle + 1;
            out_ready = (stress_cycle % 5 != 2);
        end
        else if (rst_n) begin
            out_ready = 1'b1;
        end
    end

    function automatic integer signed coeff(input integer index);
        case (index)
            0: coeff = 287;
            1: coeff = 1571;
            2: coeff = 5375;
            3: coeff = 9151;
            4: coeff = 9151;
            5: coeff = 5375;
            6: coeff = 1571;
            7: coeff = 287;
            default: coeff = 0;
        endcase
    endfunction

    function automatic logic signed [15:0] reference_model(
        input logic signed [15:0] sample
    );

        longint signed accumulator;
        longint signed rounded;
        integer k;

        begin
            accumulator = 0;

            accumulator =
                accumulator + sample * coeff(0);

            for (k = 1; k < NUM_TAPS; k++) begin
                accumulator = accumulator +
                    history[k-1] * coeff(k);
            end

            // Round to nearest, ties away from zero.
            if (accumulator >= 0)
                rounded = (accumulator + 16384) >>> 15;
            else
                rounded = -(((-accumulator) + 16384) >>> 15);

            // Saturate to signed 16-bit.
            if (rounded > 32767)
                reference_model = 16'sh7FFF;
            else if (rounded < -32768)
                reference_model = 16'sh8000;
            else
                reference_model = rounded[15:0];

            // Update input history.
            for (k = NUM_TAPS-1; k > 0; k--)
                history[k] = history[k-1];

            history[0] = sample;
        end
    endfunction

    // Generate expected output for every accepted input.
    always @(posedge clk) begin
        if (rst_n && in_valid && in_ready) begin
            if (write_idx >= MAX_TESTS) begin
                $fatal(1, "Expected-output buffer overflow");
            end

            expected[write_idx] = reference_model(in_data);
            write_idx = write_idx + 1;
        end
    end

    // Compare every output on the actual handshake edge.
    always @(posedge clk) begin
        if (rst_n && out_valid && out_ready) begin

            if (read_idx >= write_idx) begin
                $display("ERROR: Unexpected output");
                errors = errors + 1;
            end
            else if (out_data !== expected[read_idx]) begin
                $display(
                    "ERROR sample %0d: expected %0d, got %0d",
                    read_idx,
                    expected[read_idx],
                    out_data
                );

                errors = errors + 1;
            end

            read_idx = read_idx + 1;
        end
    end

    // Send one sample and insert a gap before the next.
    task automatic send_sample(input integer signed value);
        begin
            @(negedge clk);

            in_data = value;
            in_valid = 1'b1;

            do begin
                @(posedge clk);
            end while (!in_ready);

            @(negedge clk);
            in_valid = 1'b0;
        end
    endtask

    // Send continuous samples without inserting valid gaps.
    task automatic send_stream_sample(input integer signed value);
        begin
            @(negedge clk);

            in_data = value;
            in_valid = 1'b1;

            do begin
                @(posedge clk);
            end while (!in_ready);
        end
    endtask

    task automatic reset_dut;
        integer k;
        begin
            @(negedge clk);

            rst_n = 0;
            in_valid = 0;
            out_ready = 1;

            stress_mode = 0;
            stress_cycle = 0;

            for (k = 0; k < NUM_TAPS; k++)
                history[k] = 0;

            repeat (3) @(negedge clk);

            rst_n = 1;
        end
    endtask

    initial begin

        $dumpfile("sim/fir_filter.vcd");
        $dumpvars(0, tb_fir_filter);

        reset_dut();

        $display("\nStarting FIR verification...");
        $display("============================");

        // Test 1: Impulse response
        $display("Test 1: Impulse response");

        send_sample(16384);

        repeat (8)
            send_sample(0);

        // Test 2: DC input
        $display("Test 2: DC response");

        repeat (16)
            send_sample(12000);

        // Test 3: Positive saturation
        $display("Test 3: Positive full scale");

        repeat (12)
            send_sample(32767);

        // Test 4: Negative saturation
        $display("Test 4: Negative full scale");

        repeat (12)
            send_sample(-32768);

        // Test 5: Alternating input
        $display("Test 5: Alternating input");

        repeat (20) begin
            send_sample(20000);
            send_sample(-20000);
        end

        // Drain previous tests.
        repeat (8) @(negedge clk);

        // Test 6: Continuous streaming with backpressure.
        $display("Test 6: Continuous streaming + backpressure");

        stress_cycle = 0;
        stress_mode = 1'b1;

        for (i = 0; i < 100; i++) begin
            send_stream_sample((i * 7919) % 65536 - 32768);
        end

        // Stop input generation and release backpressure.
        @(negedge clk);

        in_valid = 1'b0;
        stress_mode = 1'b0;
        out_ready = 1'b1;

        // Allow pipeline to drain.
        repeat (8) @(negedge clk);

        $display("\n============================");
        $display("Accepted inputs: %0d", write_idx);
        $display("Received outputs: %0d", read_idx);
        $display("Errors: %0d", errors);

        if (errors == 0 && write_idx == read_idx)
            $display("RESULT: ALL TESTS PASSED");
        else
            $display("RESULT: TEST FAILED");

        $finish;
    end

endmodule

`default_nettype wire
