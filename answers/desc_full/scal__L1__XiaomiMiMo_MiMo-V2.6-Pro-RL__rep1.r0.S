/*
 * void scal(long n, double a, double *x);
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *
 * Strategy: vector multiply with 256-bit (4 doubles) packed operations,
 * a 16-doubles/iteration main loop for large n, then 4-wide, 2-wide and
 * scalar clean-up loops for the remainder.  Only read/write forms that are
 * safe for any alignment are used (vmovupd / vmulsd), so no alignment
 * prologue is needed.  No external calls.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do     */
        jle     .Ldone

        /* ymm1 = [a, a, a, a]
         * vmovddup + vinsertf128 (both plain AVX) instead of vbroadcastsd,
         * so the code runs on any AVX-capable CPU.                       */
        vmovddup        %xmm0, %xmm1    /* xmm1 = [a, a]               */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1   /* ymm1 = [a,a,a,a]   */

        /* -------- main loop: 16 doubles (128 bytes) per iteration ----- */
        cmpq    $16, %rdi
        jb      .Lsmall

        movq    %rdi, %rcx              /* 16-element blocks            */
        shrq    $4, %rcx
        andq    $15, %rdi               /* leftover count (< 16)        */

        .p2align 4
.Lbig:
        vmovupd  (  %rsi), %ymm2
        vmovupd  32(%rsi), %ymm3
        vmovupd  64(%rsi), %ymm4
        vmovupd  96(%rsi), %ymm5

        vmulpd   %ymm1, %ymm2, %ymm2
        vmulpd   %ymm1, %ymm3, %ymm3
        vmulpd   %ymm1, %ymm4, %ymm4
        vmulpd   %ymm1, %ymm5, %ymm5

        vmovupd  %ymm2,   0(%rsi)
        vmovupd  %ymm3,  32(%rsi)
        vmovupd  %ymm4,  64(%rsi)
        vmovupd  %ymm5,  96(%rsi)

        addq    $128, %rsi
        decq    %rcx
        jnz     .Lbig

.Lsmall:
        /* ---- 4 doubles (one ymm) at a time ------------------------- */
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* number of 4-element blocks   */
        andq    $3, %rdi                /* remaining count (< 4)        */
        testq   %rcx, %rcx
        jz      .Ltail2

        .p2align 4
.Lv4:
        vmovupd  (%rsi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vmovupd  %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lv4

        /* ---- 2 doubles (one xmm) ---------------------------------- */
.Ltail2:
        testb   $2, %dil
        jz      .Ltail1
        vmovupd  (%rsi), %xmm2
        vmulpd   %xmm1, %xmm2, %xmm2
        vmovupd  %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi

        /* ---- last element ----------------------------------------- */
.Ltail1:
        testb   $1, %dil
        jz      .Ldone
        vmulsd   (%rsi), %xmm0, %xmm2   /* xmm2 = a * x[n-1]           */
        vmovsd   %xmm2, (%rsi)

.Ldone:
        vzeroupper                      /* avoid AVX->SSE penalty for caller */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
