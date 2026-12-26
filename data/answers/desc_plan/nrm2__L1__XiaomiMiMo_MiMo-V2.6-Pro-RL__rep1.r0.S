/*
 * double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * System V AMD64:  n in %rdi, x in %rsi, result in %xmm0.
 * Uses AVX/AVX2 (256-bit) for the bulk, scalar SSE/AVX for the tail.
 * No calls, no stack use, no callee-saved registers touched.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        /* Defensive: n <= 0 -> return 0.0 without touching memory. */
        testq   %rdi, %rdi
        jle     .Lnrm2_zero

        movq    %rdi, %rax
        shrq    $3, %rax              /* %rax = n >> 3 : # of 8-double blocks */
        movq    %rdi, %rdx
        andq    $3, %rdx              /* %rdx = n & 3  : # of scalar leftovers */

        vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator A (4 lanes) */
        vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator B (4 lanes) */
        vxorpd  %ymm6, %ymm6, %ymm6   /* scalar tail sum */

        testq   %rax, %rax
        jz      .Lnrm2_four

        /* ---------- main loop: 8 doubles per iteration, 64-byte stride -------- */
.Lnrm2_main:
        vmovupd (%rsi), %ymm3         /* x[i..i+3]   */
        vmovupd 32(%rsi), %ymm4       /* x[i+4..i+7] */
        vmulpd  %ymm3, %ymm3, %ymm3   /* square      */
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm1, %ymm1   /* accumulate  */
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $64, %rsi
        decq    %rax
        jnz     .Lnrm2_main

        /* ---------- one optional 4-double vector step ------------------------ */
.Lnrm2_four:
        testq   $4, %rdi              /* (n & 4) != 0  */
        jz      .Lnrm2_scalar
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $32, %rsi

        /* ---------- scalar tail: 0..3 elements, 8-byte stride ---------------- */
.Lnrm2_scalar:
        testq   %rdx, %rdx
        jz      .Lnrm2_reduce
.Lnrm2_scalar_loop:
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lnrm2_scalar_loop

        /* ---------- reduction, sqrt ----------------------------------------- */
.Lnrm2_reduce:
        vaddpd          %ymm2, %ymm1, %ymm1      /* fold B into A          */
        vextractf128    $1, %ymm1, %xmm2         /* lanes 2,3              */
        vaddpd          %xmm2, %xmm1, %xmm1      /* 2 lanes left           */
        vunpckhpd       %xmm1, %xmm1, %xmm2      /* high lane -> both lanes*/
        vaddsd          %xmm2, %xmm1, %xmm1      /* full vector sum        */
        vaddsd          %xmm6, %xmm1, %xmm0      /* + scalar tail          */
        vzeroupper
        sqrtsd          %xmm0, %xmm0
        ret

.Lnrm2_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
