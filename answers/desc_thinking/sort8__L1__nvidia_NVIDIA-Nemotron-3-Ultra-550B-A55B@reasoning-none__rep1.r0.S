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
    .p2align 4
.Lgroup_loop:
    /* Load 8 elements (8*8=64 bytes) from a + rax*8 into ymm0 */
    vmovdqu (%rsi,%rax,8), %ymm0
    /* Sort the 8 elements in ymm0 using a sorting network:
     * We'll extract to GP registers, sort with conditional moves,
     * then store back. This avoids complex permute/shuffle logic.
     */
    vmovq   %xmm0, %r8            /* a[0] */
    vmovq   %xmm1, %r9            /* a[1] */
    vmovq   %xmm2, %r10           /* a[2] */
    vmovq   %xmm3, %r11           /* a[3] */
    vextracti128 $1, %ymm0, %xmm4
    vmovq   %xmm4, %r12           /* a[4] */
    vmovq   %xmm5, %r13           /* a[5] */
    vmovq   %xmm6, %r14           /* a[6] */
    vmovq   %xmm7, %r15           /* a[7] */

    /* Now we have 8 values in r8..r15. Perform a 8-element sorting network
     * (e.g., Batcher's odd-even mergesort for 8 inputs).
     * We'll use a sequence of compare-exchange (min/max) via conditional moves.
     * Since they are signed, use signed comparisons.
     * Macro-like sequence:
     * For each pair (i,j) in the network:
     *   cmp %reg_i, %reg_j
     *   cmovg %reg_i, %reg_j   ; if reg_i > reg_j, swap
     *   cmovl %reg_j, %reg_i
     * But easier: use min/max via conditional moves:
     *   mov %reg_i, %tmp
     *   cmp %reg_j, %reg_i
     *   cmovg %reg_j, %reg_i   ; reg_i = min
     *   cmovl %tmp, %reg_j     ; reg_j = max
     * We'll use a register as temporary (e.g., rax).
     * However, we have many registers; we can do pairwise swaps with a temp.
     * Let's define a macro in assembly via repetition.
     * We'll write out the 19 comparators of Batcher's 8-sorter.
     * Indices: 0..7 correspond to r8..r15.
     * Comparators (i,j) where i<j:
     * Stage 1: (0,1), (2,3), (4,5), (6,7)
     * Stage 2: (0,2), (1,3), (4,6), (5,7)
     * Stage 3: (1,2), (5,6)
     * Stage 4: (0,4), (1,5), (2,6), (3,7)
     * Stage 5: (2,4), (3,5)
     * Stage 6: (1,2), (3,4), (5,6)
     * Stage 7: (2,3), (4,5)
     * Stage 8: (3,4)
     * Total 19 comparators.
     * We'll implement each with a temporary register (rax).
     */
    /* Stage 1 */
    /* (0,1): r8,r9 */
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovl %rax, %r9
    /* (2,3): r10,r11 */
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovl %rax, %r11
    /* (4,5): r12,r13 */
    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovl %rax, %r13
    /* (6,7): r14,r15 */
    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovl %rax, %r15

    /* Stage 2 */
    /* (0,2): r8,r10 */
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovl %rax, %r10
    /* (1,3): r9,r11 */
    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovl %rax, %r11
    /* (4,6): r12,r14 */
    movq %r12, %rax
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovl %rax, %r14
    /* (5,7): r13,r15 */
    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovl %rax, %r15

    /* Stage 3 */
    /* (1,2): r9,r10 */
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovl %rax, %r10
    /* (5,6): r13,r14 */
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovl %rax, %r14

    /* Stage 4 */
    /* (0,4): r8,r12 */
    movq %r8, %rax
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovl %rax, %r12
    /* (1,5): r9,r13 */
    movq %r9, %rax
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovl %rax, %r13
    /* (2,6): r10,r14 */
    movq %r10, %rax
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovl %rax, %r14
    /* (3,7): r11,r15 */
    movq %r11, %rax
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovl %rax, %r15

    /* Stage 5 */
    /* (2,4): r10,r12 */
    movq %r10, %rax
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovl %rax, %r12
    /* (3,5): r11,r13 */
    movq %r11, %rax
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovl %rax, %r13

    /* Stage 6 */
    /* (1,2): r9,r10 */
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovl %rax, %r10
    /* (3,4): r11,r12 */
    movq %r11, %rax
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovl %rax, %r12
    /* (5,6): r13,r14 */
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovl %rax, %r14

    /* Stage 7 */
    /* (2,3): r10,r11 */
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovl %rax, %r11
    /* (4,5): r12,r13 */
    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovl %rax, %r13

    /* Stage 8 */
    /* (3,4): r11,r12 */
    movq %r11, %rax
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovl %rax, %r12

    /* Now r8..r15 hold sorted values. Pack back into ymm0. */
    vmovq %r8, %xmm0
    vmovq %r9, %xmm1
    vmovq %r10, %xmm2
    vmovq %r11, %xmm3
    vmovq %r12, %xmm4
    vmovq %r13, %xmm5
    vmovq %r14, %xmm6
    vmovq %r15, %xmm7
    vinserti128 $1, %xmm4, %ymm0, %ymm0   /* combine low 128 (xmm0-3) and high 128 (xmm4-7) */
    /* Actually, we need to build ymm0 from two 128-bit parts.
     * We have xmm0..xmm3 as low 4, xmm4..xmm7 as high 4.
     * But vinserti128 only inserts 128 bits. Better: use vmovdqa to memory and reload? 
     * Or use vinserti128 twice? Actually, we can do:
     *   vmovdqa %xmm0, %xmm0 (low)
     *   vinserti128 $1, %xmm4, %ymm0, %ymm0  -> but %xmm4 is not the high 128 of ymm0; we need to combine xmm4..xmm7 into a 128-bit register.
     * We have 8 separate 64-bit values in xmm0..xmm7 (each holding one qword in low 64 bits).
     * We need to pack them into two 128-bit registers: low = [xmm0,xmm1,xmm2,xmm3]? Wait, each xmm register holds one 64-bit value in its low 64 bits. The upper 64 bits are garbage.
     * We need to combine them into two 128-bit registers each holding four 64-bit values.
     * We can use vpunpcklqdq and vpunpckhqdq to interleave, but simpler: store to stack and reload with vmovdqu.
     * Since we have to store back to memory anyway, we can just store the 8 registers directly to memory using movq.
     * That avoids AVX pack/unpack overhead.
     */
    /* Store sorted values back to memory */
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

.Ldone:
    vzeroupper
    ret
.size sort8, .-sort8
