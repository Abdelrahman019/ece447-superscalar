// Verilator main() that also writes the coverage database (used by scripts/coverage.py)
#include "verilated.h"
#include "verilated_cov.h"
#include "Vtb_cpu.h"
int main(int argc, char** argv) {
    VerilatedContext ctx; ctx.commandArgs(argc, argv);
    Vtb_cpu top{&ctx};
    while (!ctx.gotFinish()) {
        top.eval();
        if (!top.eventsPending()) break;
        ctx.time(top.nextTimeSlot());
    }
    top.final();
    ctx.coveragep()->write("coverage.dat");
    return 0;
}
