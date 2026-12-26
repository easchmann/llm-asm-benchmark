#include <linux/unistd.h>

.section .text
    .globl sort8
    .type sort8, @function
sort8:
    /* 
     * void sort8(long n, long *a)
     * RDI = n (count, multiple of 8)
     * RSI = a (pointer to array)
     * 
     * Implementation: Scalar register sort using 8 GPRs (R8-R15).
     * Load 8 elements, execute 19 compare-swaps from sorting network,
     * store back. Loop over n/8 groups.
     */

    /* Save callee-saved registers we use for data: R12-R15 */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx         /* RCX = n (loop counter) */
    movq %rsi, %rdx         /* RDX = a (pointer) */
    shrq $3, %rcx           /* RCX = n / 8 */
    testq %rcx, %rcx
    jz .L_done

.L_outer_loop:
    /* Load 8 elements into R8-R15 */
    movq (%rdx), %r8
    movq 8(%rdx), %r9
    movq 16(%rdx), %r10
    movq 24(%rdx), %r11
    movq 32(%rdx), %r12
    movq 40(%rdx), %r13
    movq 48(%rdx), %r14
    movq 56(%rdx), %r15

    /* 
     * MACRO: CMPSWAP reg_lo, reg_hi
     * Compares reg_lo and reg_hi, swaps if reg_lo > reg_hi.
     * Uses RAX as temporary.
     * Expands to:
     *   cmpq reg_hi, reg_lo     # Sets flags for reg_hi - reg_lo
     *   jle 1f                  # Jump if reg_hi <= reg_lo (i.e., reg_lo >= reg_hi, correct order)
     *   movq reg_lo, %rax       # Swap: save reg_lo
     *   movq reg_hi, reg_lo     # reg_lo = reg_hi (smaller)
     *   movq %rax, reg_hi       # reg_hi = old reg_lo (larger)
     * 1:
     */

    /* Step 0: {0, 1} -> R8, R9 */
    cmpq %r9, %r8
    jle .L0_done
    movq %r8, %rax
    movq %r9, %r8
    movq %rax, %r9
.L0_done:

    /* Step 1: {2, 3} -> R10, R11 */
    cmpq %r11, %r10
    jle .L1_done
    movq %r10, %rax
    movq %r11, %r10
    movq %rax, %r11
.L1_done:

    /* Step 2: {4, 5} -> R12, R13 */
    cmpq %r13, %r12
    jle .L2_done
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13
.L2_done:

    /* Step 3: {6, 7} -> R14, R15 */
    cmpq %r15, %r14
    jle .L3_done
    movq %r14, %rax
    movq %r15, %r14
    movq %rax, %r15
.L3_done:

    /* Step 4: {0, 2} -> R8, R10 */
    cmpq %r10, %r8
    jle .L4_done
    movq %r8, %rax
    movq %r10, %r8
    movq %rax, %r10
.L4_done:

    /* Step 5: {1, 3} -> R9, R11 */
    cmpq %r11, %r9
    jle .L5_done
    movq %r9, %rax
    movq %r11, %r9
    movq %rax, %r11
.L5_done:

    /* Step 6: {4, 6} -> R12, R14 */
    cmpq %r14, %r12
    jle .L6_done
    movq %r12, %rax
    movq %r14, %r12
    movq %rax, %r14
.L6_done:

    /* Step 7: {5, 7} -> R13, R15 */
    cmpq %r15, %r13
    jle .L7_done
    movq %r13, %rax
    movq %r15, %r13
    movq %rax, %r15
.L7_done:

    /* Step 8: {1, 2} -> R9, R10 */
    cmpq %r10, %r9
    jle .L8_done
    movq %r9, %rax
    movq %r10, %r9
    movq %rax, %r10
.L8_done:

    /* Step 9: {5, 6} -> R13, R14 */
    cmpq %r14, %r13
    jle .L9_done
    movq %r13, %rax
    movq %r14, %r13
    movq %rax, %r14
.L9_done:

    /* Step 10: {0, 4} -> R8, R12 */
    cmpq %r12, %r8
    jle .L10_done
    movq %r8, %rax
    movq %r12, %r8
    movq %rax, %r12
.L10_done:

    /* Step 11: {3, 7} -> R11, R15 */
    cmpq %r15, %r11
    jle .L11_done
    movq %r11, %rax
    movq %r15, %r11
    movq %rax, %r15
.L11_done:

    /* Step 12: {1, 5} -> R9, R13 */
    cmpq %r13, %r9
    jle .L12_done
    movq %r9, %rax
    movq %r13, %r9
    movq %rax, %r13
.L12_done:

    /* Step 13: {2, 6} -> R10, R14 */
    cmpq %r14, %r10
    jle .L13_done
    movq %r10, %rax
    movq %r14, %r10
    movq %rax, %r14
.L13_done:

    /* Step 14: {1, 4} -> R9, R12 */
    cmpq %r12, %r9
    jle .L14_done
    movq %r9, %rax
    movq %r12, %r9
    movq %rax, %r12
.L14_done:

    /* Step 15: {3, 6} -> R11, R14 */
    cmpq %r14, %r11
    jle .L15_done
    movq %r11, %rax
    movq %r14, %r11
    movq %rax, %r14
.L15_done:

    /* Step 16: {2, 4} -> R10, R12 */
    cmpq %r12, %r10
    jle .L16_done
    movq %r10, %rax
    movq %r12, %r10
    movq %rax, %r12
.L16_done:

    /* Step 17: {3, 5} -> R11, R13 */
    cmpq %r13, %r11
    jle .L17_done
    movq %r11, %rax
    movq %r13, %r11
    movq %rax, %r13
.L17_done:

    /* Step 18: {3, 4} -> R11, R12 */
    cmpq %r12, %r11
    jle .L18_done
    movq %r11, %rax
    movq %r12, %r11
    movq %rax, %r12
.L18_done:

    /* Store sorted 8 elements back to memory */
    movq %r8, (%rdx)
    movq %r9, 8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)
    movq %r12, 32(%rdx)
    movq %r13, 40(%rdx)
    movq %r14, 48(%rdx)
    movq %r15, 56(%rdx)

    /* Next group */
    addq $64, %rdx
    decq %rcx
    jnz .L_outer_loop

.L_done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

    .size sort8, .-sort8
