#include "platform.h"
#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
#include <stdint.h>

#if defined(XPAR_MOVAVG_IP_0_S_AXI_BASEADDR)
#define MOVAVG_BASE XPAR_MOVAVG_IP_0_S_AXI_BASEADDR
#elif defined(XPAR_MOVAVG_IP_0_S00_AXI_BASEADDR)
#define MOVAVG_BASE XPAR_MOVAVG_IP_0_S00_AXI_BASEADDR
#elif defined(XPAR_MOVAVG_IP_0_BASEADDR)
#define MOVAVG_BASE XPAR_MOVAVG_IP_0_BASEADDR
#else
#error "Find the MOVAVG base address macro in xparameters.h and map it to MOVAVG_BASE."
#endif
#define MOVAVG_CTRL   0x00U
#define MOVAVG_SAMPLE 0x04U
#define MOVAVG_AVG    0x08U
#define MOVAVG_STATUS 0x0CU
#define CTRL_MODE16   0x01U
#define CTRL_CLEAR    0x02U
#define STATUS_FULL   0x01U

static void start_window(unsigned window)
{
    u32 mode = (window == 16U) ? CTRL_MODE16 : 0U;
    Xil_Out32(MOVAVG_BASE + MOVAVG_CTRL, mode | CTRL_CLEAR);
}

static void push_sample(int16_t sample)
{
    Xil_Out32(MOVAVG_BASE + MOVAVG_SAMPLE, (u32)(uint16_t)sample);
}

static int run_ramp(unsigned window)
{
    int failed = 0;

    start_window(window);
    for (unsigned i = 1; i <= window + 1; ++i) {
        int sample = 10 * (int)i;
        push_sample((int16_t)sample);

        u32 status = Xil_In32(MOVAVG_BASE + MOVAVG_STATUS);
        unsigned count = (status >> 8) & 0x1FU;
        unsigned full = status & STATUS_FULL;
        int average = (int32_t)Xil_In32(MOVAVG_BASE + MOVAVG_AVG);
        unsigned expected_count = (i < window) ? i : window;
        unsigned expected_full = (i >= window);
        int expected_avg = expected_full ? sample - 5 * ((int)window - 1) : 0;

        if (count != expected_count || full != expected_full || average != expected_avg) {
            xil_printf("FAIL N=%d sample=%d count=%d full=%d avg=%d expected_avg=%d\r\n",
                       (int)window, sample, (int)count, (int)full, average, expected_avg);
            failed = 1;
        } else if (full) {
            xil_printf("N=%d sample=%d avg=%d\r\n", (int)window, sample, average);
        }
    }
    return failed;
}

int main(void)
{
    init_platform();
    xil_printf("\r\n--- MOVAVG IP / DE 48 ---\r\n");

    int failed = run_ramp(8);
    failed |= run_ramp(16);

    start_window(16);
    for (int i = 0; i < 16; ++i) {
        push_sample(-1);
    }
    u32 status = Xil_In32(MOVAVG_BASE + MOVAVG_STATUS);
    int average = (int32_t)Xil_In32(MOVAVG_BASE + MOVAVG_AVG);
    xil_printf("N=16 sample=-1 avg=%d\r\n", average);
    if (status != 0x1001U || average != -1) {
        failed = 1;
    }

    xil_printf(failed ? "FAIL\r\n" : "PASS\r\n");
    cleanup_platform();
    return failed ? XST_FAILURE : XST_SUCCESS;
}
