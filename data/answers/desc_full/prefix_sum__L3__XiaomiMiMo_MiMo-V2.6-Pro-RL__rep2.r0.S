/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a,  rdx = out
 *
 * Implementation
 * --------------
 * The input is processed 16 elements at a time using four 256-bit
 * vectors (4 x int64 each):
 *
 *   1. the inclusive prefix sum inside each 4-element vector is built
 *      with a within-lane byte shift (`vpslldq`), a cross-lane element
 *      shuffle (`vpermq`) and two additions;
 *   2. the running total (kept broadcast in all four lanes of ymm9) is
 *      added to every element and then the grand total of each vector
 *      (its last element) is broadcast into the following vectors, so
 *      the vectors are chained into one global prefix sum.
 *   3. the remaining n % 16 elements are done with a small scalar loop.
 *
 * Registers:
 *   ymm9    running total, replicated in all four 64-bit lanes
 *   ymm0-7  four input vectors and their scratch
 *   rcx     main loop counter
 *   rax/rdi scalar total / tail counter
 * No callee-saved registers are used, no stack is used, nothing is called.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor   %ymm9, %ymm9, %ymm9          /* running total = 0          */

        mov     %rdi, %rcx
        shr     $4, %rcx                     /* rcx = n / 16               */
        jz      .Lrest                       /* n < 16 -> scalar path      */

        .p2align 4
.Lloop16:
        vmovdqu 0(%rsi),   %ymm0
        vmovdqu 32(%rsi),  %ymm2
        vmovdqu 64(%rsi),  %ymm4
        vmovdqu 96(%rsi),  %ymm6

        /* ---------- inclusive prefix inside the first 4 elements -------- */
        vpslldq     $8, %ymm0, %ymm1         /* [x0,x1,x2,x3] -> [0,x0,0,x2] */
        vpaddq      %ymm1, %ymm0, %ymm0      /* [x0, x0+x1, x2, x2+x3]       */
        vpermq      $0x55, %ymm0, %ymm1      /* replicate element 1          */
        vperm2i128  $0x08, %ymm1, %ymm1, %ymm1 /* -> [0,0,s01,s01]           */
        vpaddq      %ymm1, %ymm0, %ymm0      /* full prefix of the 4         */

        /* ---------- inclusive prefix inside the second 4 elements ------- */
        vpslldq     $8, %ymm2, %ymm3
        vpaddq      %ymm3, %ymm2, %ymm2
        vpermq      $0x55, %ymm2, %ymm3
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm3
        vpaddq      %ymm3, %ymm2, %ymm2

        /* ---------- inclusive prefix inside the third 4 elements -------- */
        vpslldq     $8, %ymm4, %ymm5
        vpaddq      %ymm5, %ymm4, %ymm4
        vpermq      $0x55, %ymm4, %ymm5
        vperm2i128  $0x08, %ymm5, %ymm5, %ymm5
        vpaddq      %ymm5, %ymm4, %ymm4

        /* ---------- inclusive prefix inside the fourth 4 elements ------- */
        vpslldq     $8, %ymm6, %ymm7
        vpaddq      %ymm7, %ymm6, %ymm6
        vpermq      $0x55, %ymm6, %ymm7
        vperm2i128  $0x08, %ymm7, %ymm7, %ymm7
        vpaddq      %ymm7, %ymm6, %ymm6

        /* ---------- propagate the running total through the 4 vectors --- */
        vpaddq      %ymm9, %ymm0, %ymm0
        vpermq      $0xFF, %ymm0, %ymm1      /* total after  4 elements      */
        vpaddq      %ymm1, %ymm2, %ymm2
        vpermq      $0xFF, %ymm2, %ymm1      /* total after  8 elements      */
        vpaddq      %ymm1, %ymm4, %ymm4
        vpermq      $0xFF, %ymm4, %ymm1      /* total after 12 elements      */
        vpaddq      %ymm1, %ymm6, %ymm6
        vpermq      $0xFF, %ymm6, %ymm9      /* total after 16 elements      */

        vmovdqu     %ymm0, 0(%rdx)
        vmovdqu     %ymm2, 32(%rdx)
        vmovdqu     %ymm4, 64(%rdx)
        vmovdqu     %ymm6, 96(%rdx)

        add     $128, %rsi
        add     $128, %rdx
        dec     %rcx
        jnz     .Lloop16

        /* ---------- remaining n % 16 elements (scalar) ------------------ */
.Lrest:
        vmovq   %xmm9, %rax                  /* running total to a scalar   */
        and     $15, %rdi                    /* n & 15 elements left        */
        jz      .Ldone

.Lrest_loop:
        add     (%rsi), %rax
        mov     %rax, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Lrest_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
