/*
 * axpy: y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   %rdi   = n      (becomes the remaining element counter)
 *   %xmm0  = a      (broadcast into all lanes of %ymm0)
 *   %rsi   = x      (running pointer)
 *   %rdx   = y      (running pointer, both load source and store target)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.
 * Uses only SSE2/AVX/AVX2 instructions (no AVX-512, no FMA).
 * No calls, no stack frame, no red-zone use, no callee-saved registers touched.
 */

        .text
        .globl  axpy
        .type   axpy,@function
axpy:
        /* Broadcast the scalar 'a' into all four 64-bit lanes of %ymm0.
           The low two lanes of %xmm0 are then also 'a', which the 128-bit
           and scalar tails reuse. */
        vbroadcastsd %xmm0, %ymm0

        /* ---------------- main loop: 4 doubles (256 bits) per step ------- */
        cmp     $4, %rdi
        jl      .Ltail2                 /* n < 4: skip the vector loop */

.Lloop4:
        vmovupd (%rsi), %ymm1           /* x[4k .. 4k+3]  (unaligned load) */
        vmovupd (%rdx), %ymm2           /* y[4k .. 4k+3]                   */
        vmulpd  %ymm0, %ymm1, %ymm1     /* a * x[]                         */
        vaddpd  %ymm2, %ymm1, %ymm1     /* + y[]                           */
        vmovupd %ymm1, (%rdx)           /* store back to y                 */
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        cmp     $4, %rdi
        jge     .Lloop4

        /* On exit %rdi = n % 4 in {0,1,2,3}; pointers at element (n - n%4). */

        /* ---------------- tail step A: 2 doubles (128 bits) ------------- */
.Ltail2:
        cmp     $2, %rdi
        jl      .Ltail1                 /* remainder < 2 -> done with this */

        vmovupd (%rsi), %xmm1
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm0, %xmm1, %xmm1      /* %xmm0 lanes 0,1 hold a */
        vaddpd  %xmm2, %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

        /* ---------------- tail step B: 1 double (64 bits) ---------------- */
.Ltail1:
        test    %rdi, %rdi
        jle     .Ldone                  /* nothing left (or n <= 0) */

        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1      /* lane 0 of %xmm0 is a */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

        /* ---------------- epilogue -------------------------------------- */
.Ldone:
        vzeroupper                      /* avoid AVX<->SSE transition costs */
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
