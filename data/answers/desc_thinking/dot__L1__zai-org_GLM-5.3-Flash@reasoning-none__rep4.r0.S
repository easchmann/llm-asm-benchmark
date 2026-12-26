/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 * Computes s = sum_{i=0}^{n-1} x[i]*y[i].
 *
 * Strategy:
 *   - main loop processes 4 doubles per iteration with 256-bit AVX
 *     (unaligned loads, so no alignment assumptions about x / y)
 *   - a scalar loop handles the last (n % 4) elements
 *   - the 4 vector lanes are horizontally reduced at the end
 *
 * Only SSE2/AVX instructions are used (no AVX-512, no FMA, no calls).
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* ---- split trip count into vector blocks + scalar tail ---- */
        movq    %rdi, %rax              /* %rax = n                        */
        shrq    $2, %rax                /* %rax = n / 4  (full ymm blocks) */
        andl    $3, %edi                /* %edi = n % 4  (leftover count)  */

        vpxor   %ymm1, %ymm1, %ymm1     /* vector accumulator = 0          */
        vpxor   %xmm0, %xmm0, %xmm0     /* scalar accumulator = 0          */

        testq   %rax, %rax
        je      .Ltail

        /* ---- main loop: 4 doubles per iteration ---- */
        .p2align 4
.Lvector_loop:
        vmovupd (%rsi), %ymm2           /* load x[i..i+3]                  */
        vmulpd  (%rdx), %ymm2, %ymm2    /* multiply by y[i..i+3]           */
        vaddpd  %ymm2, %ymm1, %ymm1     /* acc += products                 */
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rax
        jne     .Lvector_loop

        /* ---- horizontal sum of the 4 accumulator lanes -> %xmm1 ---- */
        vextractf128 $1, %ymm1, %xmm2   /* %xmm2 = a2, a3                  */
        vaddpd  %xmm2, %xmm1, %xmm1     /* %xmm1 = a0+a2, a1+a3            */
        vpermilpd $1, %xmm1, %xmm2      /* %xmm2 = a1+a3, a0+a2            */
        vaddsd  %xmm2, %xmm1, %xmm1     /* %xmm1 = full vector total       */

.Ltail:
        testl   %edi, %edi
        je      .Lmerge

        /* ---- scalar loop for the remaining n % 4 elements ---- */
.Ltail_loop:
        vmovsd  (%rsi), %xmm2           /* load x[i]                       */
        vmulsd  (%rdx), %xmm2, %xmm2    /* multiply by y[i]                */
        vaddsd  %xmm2, %xmm0, %xmm0     /* acc += product                  */
        addq    $8, %rsi
        addq    $8, %rdx
        subl    $1, %edi
        jne     .Ltail_loop

.Lmerge:
        vaddsd  %xmm1, %xmm0, %xmm0     /* add in the vector contribution  */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
