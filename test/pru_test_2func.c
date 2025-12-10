// PRU_Wiegand_DualReader_Isolated.c
#include <stdint.h>
#include <pru_cfg.h>
#include <pru_iep.h>

volatile register uint32_t __R31;

// ===== Reader 1 (IN) =====
#define R1_D1_MASK (1 << 15)   // P8_15 -> R31_15
#define R1_D0_MASK (1 << 14)   // P8_16 -> R31_14

// ===== Reader 2 (OUT) =====
#define R2_D1_MASK (1 << 6)    // P8_39 -> R31_6
#define R2_D0_MASK (1 << 7)    // P8_40 -> R31_7

#define SHARED_RAM_ADDR 0x00010000
volatile uint32_t *shared_mem = (volatile uint32_t *)SHARED_RAM_ADDR;

// ===== Constants =====
#define MAX_BITS 37
#define MIN_BITS 24
#define BIT_TIMEOUT_NS 2000000   
#define IDLE_CONFIRM_NS 15000000 
#define IEP_TICK_NS 5
#define MIN_PULSE_GAP_NS 30000

typedef struct {
    uint32_t prev_state;
    uint32_t bit_count;
    uint32_t bit_buffer;
    uint32_t last_pulse_time;
} reader_t;

// ===== Reader 1 =====
void handle_reader1(reader_t *r, uint32_t curr_state)
{
    uint32_t now = CT_IEP.TMR_CNT;
    uint32_t gap_ns = (r->bit_count > 0) ? (now - r->last_pulse_time) * IEP_TICK_NS : 0;

    if ((curr_state & R1_D1_MASK) && !(r->prev_state & R1_D1_MASK)) {
        if (gap_ns > MIN_PULSE_GAP_NS || r->bit_count == 0) {
            r->bit_buffer = (r->bit_buffer << 1) | 1;
            r->bit_count++;
            r->last_pulse_time = now;
        }
    }

    if ((curr_state & R1_D0_MASK) && !(r->prev_state & R1_D0_MASK)) {
        if (gap_ns > MIN_PULSE_GAP_NS || r->bit_count == 0) {
            r->bit_buffer = (r->bit_buffer << 1);
            r->bit_count++;
            r->last_pulse_time = now;
        }
    }

    if (r->bit_count > 0 && gap_ns > BIT_TIMEOUT_NS) {
        if ((curr_state & (R1_D1_MASK | R1_D0_MASK)) == (R1_D1_MASK | R1_D0_MASK)) {
            uint32_t idle_start = now;
            while (((__R31 & (R1_D1_MASK | R1_D0_MASK)) == (R1_D1_MASK | R1_D0_MASK)) &&
                   ((CT_IEP.TMR_CNT - idle_start) * IEP_TICK_NS < IDLE_CONFIRM_NS)) {
                __delay_cycles(100);
            }

            if ((CT_IEP.TMR_CNT - idle_start) * IEP_TICK_NS >= IDLE_CONFIRM_NS) {
                if (r->bit_count >= MIN_BITS && r->bit_count <= MAX_BITS && shared_mem[2] == 0) {
                    shared_mem[0] = r->bit_count;
                    shared_mem[1] = r->bit_buffer;
                    shared_mem[2] = 1; // data ready
                    shared_mem[3] = 1; // reader ID
                }
                r->bit_count = 0;
                r->bit_buffer = 0;
                r->last_pulse_time = 0;
            }
        }
    }
    r->prev_state = curr_state;
}

// ===== Reader 2 =====
void handle_reader2(reader_t *r, uint32_t curr_state)
{
    uint32_t now = CT_IEP.TMR_CNT;
    uint32_t gap_ns = (r->bit_count > 0) ? (now - r->last_pulse_time) * IEP_TICK_NS : 0;

    if ((curr_state & R2_D1_MASK) && !(r->prev_state & R2_D1_MASK)) {
        if (gap_ns > MIN_PULSE_GAP_NS || r->bit_count == 0) {
            r->bit_buffer = (r->bit_buffer << 1) | 1;
            r->bit_count++;
            r->last_pulse_time = now;
        }
    }

    if ((curr_state & R2_D0_MASK) && !(r->prev_state & R2_D0_MASK)) {
        if (gap_ns > MIN_PULSE_GAP_NS || r->bit_count == 0) {
            r->bit_buffer = (r->bit_buffer << 1);
            r->bit_count++;
            r->last_pulse_time = now;
        }
    }

    // Frame timeout
    if (r->bit_count > 0 && gap_ns > BIT_TIMEOUT_NS) {
        if ((curr_state & (R2_D1_MASK | R2_D0_MASK)) == (R2_D1_MASK | R2_D0_MASK)) {
            uint32_t idle_start = now;
            while (((__R31 & (R2_D1_MASK | R2_D0_MASK)) == (R2_D1_MASK | R2_D0_MASK)) &&
                   ((CT_IEP.TMR_CNT - idle_start) * IEP_TICK_NS < IDLE_CONFIRM_NS)) {
                __delay_cycles(100);
            }

            if ((CT_IEP.TMR_CNT - idle_start) * IEP_TICK_NS >= IDLE_CONFIRM_NS) {
                if (r->bit_count >= MIN_BITS && r->bit_count <= MAX_BITS && shared_mem[2] == 0) {
                    shared_mem[0] = r->bit_count;
                    shared_mem[1] = r->bit_buffer;
                    shared_mem[2] = 1; // data ready flag
                    shared_mem[3] = 2; // reader ID : 1 IN & 2 OUT
                }
                r->bit_count = 0;
                r->bit_buffer = 0;
                r->last_pulse_time = 0;
            }
        }
    }
    r->prev_state = curr_state;
}


void main(void)
{
    CT_CFG.SYSCFG_bit.STANDBY_INIT = 0;
    CT_IEP.TMR_GLB_CFG = 0x11;
    CT_IEP.TMR_CNT = 0;

    reader_t reader1 = {0}, reader2 = {0};
    reader1.prev_state = __R31 & (R1_D1_MASK | R1_D0_MASK);
    reader2.prev_state = __R31 & (R2_D1_MASK | R2_D0_MASK);

    shared_mem[0] = shared_mem[1] = shared_mem[2] = shared_mem[3] = 0;

    while (1) {
        uint32_t curr_state = __R31;

        handle_reader1(&reader1, curr_state);
        handle_reader2(&reader2, curr_state);

        __delay_cycles(100);
    }
}
