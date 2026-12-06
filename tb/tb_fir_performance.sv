
`timescale 1ns/1ps
`default_nettype none

module tb_fir_performance;

    localparam int NUM_SAMPLES = 32;

    logic clk = 0;
    logic rst_n = 0;

    logic in_valid = 0;
    logic in_ready;
    logic signed [15:0] in_data = 0;

    logic out_valid;
    logic out_ready = 1;
    logic signed [15:0] out_data;

    integer cycle_count = 0;
    integer accepted_count = 0;
    integer output_count = 0;

    integer first_input_cycle = -1;
    integer last_input_cycle = -1;

    integer first_output_cycle = -1;
    integer last_output_cycle = -1;

    integer input_span;
    integer output_span;
    integer latency;

    integer i;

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

    // Measure accepted inputs and output transfers.
    always @(posedge clk) begin

        if (!rst_n) begin
            cycle_count = 0;
        end
        else begin

            if (in_valid && in_ready) begin

                if (accepted_count == 0)
                    first_input_cycle = cycle_count;

                last_input_cycle = cycle_count;
                accepted_count = accepted_count + 1;

            end

            if (out_valid && out_ready) begin

                if (output_count == 0)
                    first_output_cycle = cycle_count;

                last_output_cycle = cycle_count;
                output_count = output_count + 1;

            end

            cycle_count = cycle_count + 1;

        end

    end

    initial begin

        $display("\n====================================");
        $display("       FIR PERFORMANCE TEST");
        $display("====================================");

        // Reset
        repeat (3) @(negedge clk);
        rst_n = 1;

        // Continuous input stream
        $display("\nSending %0d consecutive samples...",
                 NUM_SAMPLES);

        for (i = 0; i < NUM_SAMPLES; i++) begin

            @(negedge clk);

            in_valid = 1'b1;
            in_data = (i * 7919) % 65536 - 32768;

            do begin
                @(posedge clk);
            end while (!in_ready);

        end

        // Stop input stream
        @(negedge clk);
        in_valid = 1'b0;

        // Wait until every output has been transferred
        wait (output_count == NUM_SAMPLES);

        repeat (2) @(posedge clk);

        // Calculate performance metrics
        input_span =
            last_input_cycle - first_input_cycle + 1;

        output_span =
            last_output_cycle - first_output_cycle + 1;

        latency =
            first_output_cycle - first_input_cycle;

        // Report results
        $display("\n====================================");
        $display("         PERFORMANCE RESULTS");
        $display("====================================");

        $display("Accepted inputs:       %0d", accepted_count);
        $display("Received outputs:      %0d", output_count);

        $display("First input cycle:     %0d", first_input_cycle);
        $display("First output cycle:    %0d", first_output_cycle);

        $display("Measured latency:      %0d cycles", latency);

        $display("Input stream duration: %0d cycles", input_span);
        $display("Output stream duration:%0d cycles", output_span);

        $display("Input throughput:      %.3f samples/cycle",
                 real'(accepted_count) / input_span);

        $display("Output throughput:     %.3f samples/cycle",
                 real'(output_count) / output_span);

        $display("====================================");

        if (accepted_count == NUM_SAMPLES &&
            output_count == NUM_SAMPLES &&
            latency == 3 &&
            input_span == NUM_SAMPLES &&
            output_span == NUM_SAMPLES) begin

            $display("RESULT: PERFORMANCE TEST PASSED");

        end
        else begin

            $display("RESULT: PERFORMANCE TEST FAILED");

            $display("Check latency, throughput and sample counts.");

        end

        $finish;

    end

endmodule

`default_nettype wire
