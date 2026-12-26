/* double dot(long n, const double *x, const double *y)
 * System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * Uses only SSE2 instructions. Does not call any function.
 */

    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0            /* accumulator 0 (2 lanes) */
    xorpd   %xmm1, %xmm1            /* accumulator 1 */
    xorpd   %xmm2, %xmm2            /* accumulator 2 */
    xorpd   %xmm3, %xmm3            /* accumulator 3 */

    xorq    %rax, %rax              /* i = 0 */

    /* ---- main loop: 8 doubles per iteration ---- */
    movq    %rdi, %rcx
    andq    $-8, %rcx               /* rcx = n rounded down to multiple of 8 */
.Lloop8:
    cmpq    %rcx, %rax
    jae     .Lloop8_done

    movupd   (%rsi,%rax,8), %xmm4
    movupd   (%rdx,%rax,8), %xmm5
    mulpd    %xmm5, %xmm4
    addpd    %xmm4, %xmm0

    movupd  16(%rsi,%rax,8), %xmm6
    movupd  16(%rdx,%rax,8), %xmm7
    mulpd    %xmm7, %xmm6
    addpd    %xmm6, %xmm1

    movupd  32(%rsi,%rax,8), %xmm4
    movupd  32(%rdx,%rax,8), %xmm5
    mulpd    %xmm5, %xmm4
    addpd    %xmm4, %xmm2

    movupd  48(%rsi,%rax,8), %xmm6
    movupd  48(%rdx,%rax,8), %xmm7
    mulpd    %xmm7, %xmm6
    addpd    %xmm6, %xmm3

    addq    $8, %rax
    jmp     .Lloop8
.Lloop8_done:

    /* combine the four accumulators into xmm0 */
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    /* ---- second loop: 2 doubles per iteration ---- */
    movq    %rdi, %rcx
    andq    $-2, %rcx               /* rcx = n rounded down to multiple of 2 */
.Lloop2:
    cmpq    %rcx, %rax
    jae     .Lloop2_done

    movupd  (%rsi,%rax,8), %xmm4
    movupd  (%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0

    addq    $2, %rax
    jmp     .Lloop2
.Lloop2_done:

    /* ---- tail: at most one remaining element ---- */
    cmpq    %rdi, %rax
    jae     .Lreduce
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm0

.Lreduce:
    /* horizontal add of the two lanes of xmm0 */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           /* low lane of xmm1 = high lane of xmm0 */
    addsd   %xmm1, %xmm0            /* xmm0 = lane0 + lane1 */

    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
