`include "tb_pkg.sv"
import tb_pkg::*;

class scoreboard;

    mailbox #(transaction) mon2scb;

    function new(mailbox #(transaction) mon2scb);
        this.mon2scb = mon2scb;
    endfunction

    task run();

        transaction tr;

        logic signed [ACC_WIDTH-1:0] exp_acc [EIGEN_FACES];

        int eigen_face_ctr = 0;
        int per_face_cycle_count = 0;

        $display("[SCB] SCOREBOARD STARTED");

        forever begin

            mon2scb.get(tr);

            if (tr.reset) begin
                eigen_face_ctr = 0;
                per_face_cycle_count = 0;
                exp_acc = '{default:0};
            end

            if (tr.in_valid) begin

                for (int i = 0; i < PARALLEL_MACS; i++) begin
                    exp_acc[eigen_face_ctr] +=
                        $signed(tr.centred_pixels[i]) *
                        $signed(tr.weights[i]);
                end

                if (per_face_cycle_count ==
                    (4096 / PARALLEL_MACS) ) begin

                    per_face_cycle_count = 0;

                    if (eigen_face_ctr < EIGEN_FACES - 1)
                        eigen_face_ctr++;

                end
                else begin
                    per_face_cycle_count++;
                end

            end

            if (tr.acc[eigen_face_ctr] === exp_acc[eigen_face_ctr]) begin

                $display(
                    "\n[PASS][ID=%0d] acc[%0d]: EXPECTED=%0d ACTUAL=%0d \n\n",
                    tr.ID,
                    eigen_face_ctr,
                    exp_acc[eigen_face_ctr],
                    tr.acc[eigen_face_ctr]
                );
                $display ("------------------------------");

            end
            else begin

                $display(
                    "\n[FAIL][ID=%0d] acc[%0d]: EXPECTED=%0d ACTUAL=%0d \n\n",
                    tr.ID,
                    eigen_face_ctr,
                    exp_acc[eigen_face_ctr],
                    tr.acc[eigen_face_ctr]
                );
                $display ("------------------------------");

            end

        end

    endtask

endclass