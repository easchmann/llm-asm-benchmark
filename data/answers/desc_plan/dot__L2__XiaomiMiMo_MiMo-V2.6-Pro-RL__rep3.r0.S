/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax), Linux.
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0.
 *
 * Uses SSE2 + AVX + AVX2 only (no AVX-512, no FMA), unaligned loads,
 * no stack usage, no callee-saved registers, no external calls.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    .cfi_startproc

    /* ---- zero all accumulators ------------------------------------- */
    vxorpd  %ymm1, %ymm1, %ymm1     /* 4-lane accumulator A (main)      */
    vxorpd  %ymm2, %ymm2, %ymm2     /* 4-lane accumulator B (main)      */
    vxorpd  %xmm3, %xmm3, %xmm3     /* 2-lane accumulator (tail)        */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator (odd element) */

    /* ---- main loop bound: n & ~7 elements -------------------------- */
    movq    %rdi, %rax
    andq    $-8, %rax               /* blocks8 = n & ~7                 */
    leaq    (%rsi,%rax,8), %r8      /* x_end = x + blocks8*8 bytes      */
    leaq    (%rdx,%rax,8), %r9      /* y_end = y + blocks8*8 bytes      */

    .p2align 4
.Lmain:
    cmpq    %r8, %rsi
    jae     .Lmain_done

    vmovupd (%rsi),     %ymm5       /* x[8k .. 8k+3]                    */
    vmovupd 32(%rsi),   %ymm6       /* x[8k+4 .. 8k+7]                  */
    vmovupd (%rdx),     %ymm7       /* y[8k .. 8k+3]                    */
    vmovupd 32(%rdx),   %ymm8       /* y[8k+4 .. 8k+7]                  */

    vmulpd  %ymm7, %ymm5, %ymm9
    vmulpd  %ymm8, %ymm6, %ymm10
    vaddpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm10, %ymm2, %ymm2

    addq    $64, %rsi               /* 8 doubles                        */
    addq    $64, %rdx
    jmp     .Lmain

.Lmain_done:
    /* ---- SSE2 tail: (n & 7) >> 1 pairs of doubles ------------------ */
    movq    %rdi, %rcx
    andq    $7, %rcx                /* rem7 = n & 7                     */
    movq    %rcx, %rax
    shrq    $1, %rax                /* pairs = rem7 >> 1                */
    shlq    $4, %rax                /* pairs * 16 bytes                 */
    addq    %rsi, %rax              /* tail end pointer                 */

    .p2align 4
.Ltail:
    cmpq    %rax, %rsi
    jae     .Ltail_done

    vmovupd (%rsi), %xmm5           /* 2 doubles                        */
    vmovupd (%rdx), %xmm6
    vmulpd  %xmm6, %xmm5, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3

    addq    $16, %rsi
    addq    $16, %rdx
    jmp     .Ltail

.Ltail_done:
    /* ---- one possible odd element (n & 1) -------------------------- */
    testq   $1, %rdi
    jz      .Lno_odd

    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lno_odd:
    /* ---- horizontal reduction -------------------------------------- */
    vaddpd      %ymm2, %ymm1, %ymm1            /* 8 products -> 4 lanes*/
    vextractf128 $1, %ymm1, %xmm5              /* high 128 bits        */
    vaddpd      %xmm5, %xmm1, %xmm1            /* 2 lanes              */
    vpermilpd   $1, %xmm1, %xmm5               /* swap the two doubles */
    vaddsd      %xmm5, %xmm1, %xmm1            /* single double        */

    vpermilpd   $1, %xmm3, %xmm5               /* fold 2-lane tail     */
    vaddsd      %xmm5, %xmm3, %xmm3

    vaddsd      %xmm3, %xmm1, %xmm1
    vaddsd      %xmm4, %xmm1, %xmm0            /* final result         */

    vzeroupper
    ret

    .cfi_endproc
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
