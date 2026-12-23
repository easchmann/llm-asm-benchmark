/* sort8.S
 * x86-64 implementation of sort8: sorts each consecutive group of 8
 * signed 64-bit integers in-place in ascending order.
 * Calling convention: System V AMD64 ABI.
 *   rdi = n (number of elements, multiple of 8)
 *   rsi = a (pointer to array of long)
 * Uses AVX2 instructions (256-bit YMM registers).
 */
.section .text
.align 16
.globl sort8
.type sort8, @function
sort8:
    /* n in rdi, a in rsi.
     * Number of groups = n / 8.
     * We'll iterate over groups using a counter in rcx.
     */
    testq   %rdi, %rdi
    jle     .Ldone                /* if n <= 0, nothing to do */
    movq    %rdi, %rcx
    shrq    $3, %rcx              /* rcx = n / 8 (group count) */
    xorl    %eax, %eax            /* group index = 0 */

    /* Save callee-saved registers we will clobber (rbx, rbp, r12-r15) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    .p2align 4
.Lgroup_loop:
    /* Load 8 elements (8*8=64 bytes) from a + rax*8 into ymm0 */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* Extract 8 qwords from ymm0 into 8 GP registers (r8-r15) */
    vmovq   %xmm0, %r8            /* a[0] -> xmm0[63:0] */
    vpextrq $1, %xmm0, %r9        /* a[1] -> xmm0[127:64] */
    vpextrq $0, %xmm1, %r10       /* a[2] -> xmm1[63:0] (ymm0[191:128]) */
    vpextrq $1, %xmm1, %r11       /* a[3] -> xmm1[127:64] (ymm0[255:192]) */
    vextracti128 $1, %ymm0, %xmm2 /* xmm2 = ymm0[255:128] (elements 4-7) */
    vmovq   %xmm2, %r12           /* a[4] -> xmm2[63:0] */
    vpextrq $1, %xmm2, %r13       /* a[5] -> xmm2[127:64] */
    vpextrq $0, %xmm3, %r14       /* a[6] -> xmm3[63:0] (ymm0[383:320]) */
    vpextrq $1, %xmm3, %r15       /* a[7] -> xmm3[127:64] (ymm0[447:384]) */

    /* Now we have 8 values in r8..r15. Perform a 8-element sorting network
     * (Batcher's odd-even mergesort for 8 inputs).
     * We'll use a sequence of compare-exchange (min/max) via conditional moves.
     * Since they are signed, use signed comparisons.
     * We'll use rbx as temporary register for swaps.
     */

    /* Stage 1: (0,1), (2,3), (4,5), (6,7) */
    /* (0,1): r8,r9 */
    movq %r8, %rbx
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovl %rbx, %r9
    /* (2,3): r10,r11 */
    movq %r10, %rbx
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovl %rbx, %r11
    /* (4,5): r12,r13 */
    movq %r12, %rbx
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovl %rbx, %r13
    /* (6,7): r14,r15 */
    movq %r14, %rbx
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovl %rbx, %r15

    /* Stage 2: (0,2), (1,3), (4,6), (5,7) */
    /* (0,2): r8,r10 */
    movq %r8, %rbx
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovl %rbx, %r10
    /* (1,3): r9,r11 */
    movq %r9, %rbx
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovl %rbx, %r11
    /* (4,6): r12,r14 */
    movq %r12, %rbx
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovl %rbx, %r14
    /* (5,7): r13,r15 */
    movq %r13, %rbx
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovl %rbx, %r15

    /* Stage 3: (1,2), (5,6) */
    /* (1,2): r9,r10 */
    movq %r9, %rbx
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovl %rbx, %r10
    /* (5,6): r13,r14 */
    movq %r13, %rbx
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovl %rbx, %r14

    /* Stage 4: (0,4), (1,5), (2,6), (3,7) */
    /* (0,4): r8,r12 */
    movq %r8, %rbx
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovl %rbx, %r12
    /* (1,5): r9,r13 */
    movq %r9, %rbx
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovl %rbx, %r13
    /* (2,6): r10,r14 */
    movq %r10, %rbx
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovl %rbx, %r14
    /* (3,7): r11,r15 */
    movq %r11, %rbx
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovl %rbx, %r15

    /* Stage 5: (2,4), (3,5) */
    /* (2,4): r10,r12 */
    movq %r10, %rbx
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovl %rbx, %r12
    /* (3,5): r11,r13 */
    movq %r11, %rbx
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovl %rbx, %r13

    /* Stage 6: (1,2), (3,4), (5,6) */
    /* (1,2): r9,r10 */
    movq %r9, %rbx
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovl %rbx, %r10
    /* (3,4): r11,r12 */
    movq %r11, %rbx
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovl %rbx, %r12
    /* (5,6): r13,r14 */
    movq %r13, %rbx
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovl %rbx, %r14

    /* Stage 7: (2,3), (4,5) */
    /* (2,3): r10,r11 */
    movq %r10, %rbx
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovl %rbx, %r11
    /* (4,5): r12,r13 */
    movq %r12, %rbx
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovl %rbx, %r13

    /* Stage 8: (3,4) */
    /* (3,4): r11,r12 */
    movq %r11, %rbx
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovl %rbx, %r12

    /* Now r8..r15 hold sorted values. Store back to memory */
    movq %r8, (%rsi,%rax,8)
    movq %r9, 8(%rsi,%rax,8)
    movq %r10, 16(%rsi,%rax,8)
    movq %r11, 24(%rsi,%rax,8)
    movq %r12, 32(%rsi,%rax,8)
    movq %r13, 40(%rsi,%rax,8)
    movq %r14, 48(%rsi,%rax,8)
    movq %r15, 56(%rsi,%rax,8)

    /* Next group */
    addq $8, %rax
    decq %rcx
    jne .Lgroup_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Ldone:
    vzeroupper
    ret
.size sort8, .-sort8
