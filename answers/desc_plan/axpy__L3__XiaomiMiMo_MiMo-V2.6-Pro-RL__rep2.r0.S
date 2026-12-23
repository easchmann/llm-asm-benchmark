/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 calling convention:
 *   rdi    = n   (element count, n >= 1)
 *   xmm0   = a   (double scalar)
 *   rsi    = x   (pointer to n doubles)
 *   rdx    = y   (pointer to n doubles, read-modify-write)
 *
 * Computes  y[i] = a * x[i] + y[i]  for i = 0 .. n-1.
 *
 * Vectorisation: 4 doubles/iter (256-bit AVX) in the main loop,
 * 2 doubles (128-bit) mid-tail, 1 double (SSE2-level scalar) final tail.
 * All memory accesses are unaligned (no alignment is guaranteed).
 * Uses only caller-saved registers: no frame, no callee-saved saves.
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* --- Stage A: split the count, broadcast a ------------------- */
        movq    %rdi, %rcx          /* rcx = n                          */
        shrq    $2, %rcx            /* rcx = n >>> 2  (4-wide chunks)   */
        movq    %rdi, %rax          /* rax = n                          */
        andl    $3, %eax            /* rax = n & 3  (tail count 0..3)   */

        vbroadcastsd %xmm0, %ymm1   /* ymm1 = (a,a,a,a); xmm1 = (a,a)   */

        /* --- Stage B: main 256-bit loop, 4 doubles per iteration ----- */
        testq   %rcx, %rcx
        jz      .Ltail              /* n < 4 -> skip the vector loop    */

.Lloop:
        vmovupd (%rsi), %ymm2       /* ymm2 = x[4k .. 4k+3]             */
        vmovupd (%rdx), %ymm3       /* ymm3 = y[4k .. 4k+3]             */
        vmulpd  %ymm1, %ymm2, %ymm4 /* ymm4 = a * x[...]                */
        vaddpd  %ymm3, %ymm4, %ymm3 /* ymm3 = a*x + y                   */
        vmovupd %ymm3, (%rdx)       /* store updated y[...]             */
        addq    $32, %rsi           /* next 4 x elements                */
        addq    $32, %rdx           /* next 4 y elements                */
        decq    %rcx
        jnz     .Lloop

        /* --- Stage C: 128-bit tail, 2 doubles (if n&3 >= 2) ---------- */
.Ltail:
        testb   $2, %al
        jz      .Ltail1

        vmovupd (%rsi), %xmm2       /* 2 x-values                       */
        vmovupd (%rdx), %xmm3       /* 2 y-values                       */
        vmulpd  %xmm1, %xmm2, %xmm4 /* a * x                            */
        vaddpd  %xmm3, %xmm4, %xmm3 /* a*x + y                          */
        vmovupd %xmm3, (%rdx)       /* store back                       */
        addq    $16, %rsi
        addq    $16, %rdx

        /* --- Stage D: scalar tail, 1 double (if n&3 is odd) ---------- */
.Ltail1:
        testb   $1, %al
        jz      .Ldone

        vmovsd  (%rsi), %xmm2       /* x[last]                          */
        vmulsd  %xmm0, %xmm2, %xmm2 /* a * x[last]                      */
        vmovsd  (%rdx), %xmm3       /* y[last]                          */
        vaddsd  %xmm3, %xmm2, %xmm3 /* a*x + y                          */
        vmovsd  %xmm3, (%rdx)       /* store back                       */

        /* --- Epilogue ------------------------------------------------ */
.Ldone:
        vzeroupper                  /* avoid AVX->SSE penalties for caller */
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
