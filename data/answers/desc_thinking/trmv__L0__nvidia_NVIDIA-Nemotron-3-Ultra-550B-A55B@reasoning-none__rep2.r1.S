.text
.align 16
.globl trmv
.type trmv, @function
trmv:
    /* System V AMD64 ABI arguments:
     *   rdi = n (long)
     *   rsi = L (const double *)
     *   rdx = x (const double *)
     *   rcx = y (double *)
     */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* L (base) */
    movq    %rdx, %r13          /* x */
    movq    %rcx, %r14          /* y */

    testq   %rbx, %rbx
    jle     .Ldone

    /* Pre-compute n*8 (byte stride between rows) */
    leaq    (%rbx,%rbx,4), %rbp
    salq    $1, %rbp            /* %rbp = n * 8 * 2? Wait: n*8 bytes per row. */
    /* Better: n*8 */
    movq    %rbx, %rbp
    salq    $3, %rbp            /* %rbp = n * 8 (row stride in bytes) */

    xorl    %r15d, %r15d        /* i = 0 */
    xorq    %r8, %r8            /* row_ptr = L + i * n * 8 = L initially */

.Louter_loop:
    /* Initialize 4 accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax          /* j = 0 */

    /* Vector loop: process 4 doubles (ymm) per iteration while j+3 <= i */
    movq    %r15, %r9           /* r9 = i */
    subq    $3, %r9             /* r9 = i - 3 */
    cmpq    %r9, %rax           /* j <= i-3 ? */
    jg      .Lvec_done

.Lvec_loop:
    /* Load L[i, j..j+3] from row_ptr + j*8 */
    vmovupd (%r8,%rax,8), %ymm4

    /* Load x[j..j+3] */
    vmovupd (%r13,%rax,8), %ymm5

    /* Multiply */
    vmulpd  %ymm5, %ymm4, %ymm4

    /* Horizontal add within ymm4 to reduce to 4 partial sums */
    vhaddpd %ymm4, %ymm4, %ymm4         /* hadd adjacent pairs in each 128-bit lane */
    vperm2f128 $0x1, %ymm4, %ymm4, %ymm6 /* swap high/low 128-bit lanes */
    vaddpd  %ymm6, %ymm4, %ymm4         /* ymm4 now has 4 sums (2 per lane, duplicated across lanes? No, adds cross-lane) */
    /* After vhaddpd: [a+b, c+d, a+b, c+d] in each 128-bit lane? Actually vhaddpd does:
     * dst[0] = src1[0] + src1[1]
     * dst[1] = src1[2] + src1[3]
     * dst[2] = src2[0] + src2[1]
     * dst[3] = src2[2] + src2[3]
     * Since src1=src2=ymm4:
     * Lane0: [L0+L1, L2+L3, L0+L1, L2+L3]
     * vperm2f128 $1 swaps lanes: [L0+L1, L2+L3, L0+L1, L2+L3] -> same.
     * vaddpd adds lanes: [2*(L0+L1), 2*(L2+L3), ...] WRONG.
     * Correct reduction for 4 elements:
     * vhaddpd %ymm4, %ymm4, %ymm4 -> [L0+L1, L2+L3, L0+L1, L2+L3]
     * vpermilpd $0x5, %ymm4, %ymm6  -> swap pairs within 128-bit lanes? Mask 0x5 = 0101b -> [L2+L3, L0+L1, L2+L3, L0+L1]
     * vaddpd %ymm6, %ymm4, %ymm4    -> [L0+L1+L2+L3, ...] all 4 slots have total sum.
     * But we want to accumulate into 4 separate running sums (sum0, sum1, sum2, sum3) for 4-way unrolling.
     * Actually, we are processing 4 elements per iteration. We should accumulate into 4 separate scalar accumulators or a vector of 4 partial sums.
     * Let's accumulate into %ymm0 (4 partial sums).
     * vextractf128 $0, %ymm4, %xmm4
     * vextractf128 $1, %ymm4, %xmm5
     * vaddpd %xmm4, %xmm0, %xmm0  (add low 2)
     * vaddpd %xmm5, %xmm1, %xmm1  (add high 2) -> but xmm0, xmm1 are low/high of ymm0.
     * Better: keep 4 accumulators in ymm0.
     * After vmulpd, we have 4 products in ymm4.
     * We want to add them to ymm0 (which holds [sum0, sum1, sum2, sum3]).
     * But ymm4 has products [p0, p1, p2, p3]. We can just vaddpd %ymm4, %ymm0, %ymm0.
     * NO HORIZONTAL ADD NEEDED IN INNER LOOP.
     * Horizontal add only at the end of inner loop.
     * This is much faster.
     */
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax            /* j += 4 */
    cmpq    %rax, %r9
    jge     .Lvec_loop

.Lvec_done:
    /* Horizontal reduction of ymm0 (4 partial sums) -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits (sum2, sum3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [sum0+sum2, sum1+sum3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0 = [sum0+sum1+sum2+sum3, ...] */

    /* Scalar remainder loop for j where j <= i */
    cmpq    %r15, %rax           /* j > i ? */
    jg      .Lstore_result

.Lrem_loop:
    /* Load L[i, j] and x[j] */
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r13,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rax, %r15
    jge     .Lrem_loop

.Lstore_result:
    /* Store y[i] = sum */
    vmovsd  %xmm0, (%r14,%r15,8)

    /* Next row */
    incq    %r15                /* i++ */
    addq    %rbp, %r8           /* row_ptr += n*8 */
    cmpq    %r15, %rbx
    jg      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
