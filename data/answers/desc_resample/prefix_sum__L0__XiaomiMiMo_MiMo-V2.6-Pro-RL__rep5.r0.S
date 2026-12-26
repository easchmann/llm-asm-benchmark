/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   s = 0;
 *   for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * Implementation: a 4-lane (AVX2, 256-bit) loop for the bulk of the data
 * plus a scalar tail for the last n % 4 elements.
 *
 * The 4 element prefix inside one vector is computed as
 *     x = [a0, a1, a2, a3]
 *     x += <x> << 1 lane   -> [a0, a0+a1, a2, a2+a3]
 *     x += s1 broadcast into lane 1 -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
 * where s1 = a0+a1.  Then the previous running total (broadcast in ymm0)
 * is added and the resulting vector is stored; the last lane holds the new
 * running total.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        movq    %rdi, %rcx
        movq    %rdi, %r8
        shrq    $2, %r8                 /* r8  = n / 4  -> # of 4-wide blocks  */
        andq    $3, %rcx                /* rcx = n % 4  -> # of tail elements  */

        vpxor   %ymm0, %ymm0, %ymm0     /* running total, broadcast in all lanes */

        testq   %r8, %r8
        jz      .Ltail

        .p2align 4
.Lblock:
        vmovdqu (%rsi), %ymm1           /* ymm1 = [a0, a1, a2, a3]              */

        /* prefix within each 128-bit lane: [a0, a0+a1, a2, a2+a3] */
        vpslldq $8, %ymm1, %ymm2        /* ymm2 = [0, a0, 0, a2]                */
        vpaddq  %ymm2, %ymm1, %ymm1     /* ymm1 = [a0, a0+a1, a2, a2+a3]        */

        /* carry the total of lane 0 (a0+a1) into lane 1 */
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm2   /* [0, 0, a0, a0+a1]           */
        vpunpckhqdq %ymm2, %ymm2, %ymm2         /* [0, 0, a0+a1, a0+a1]        */
        vpaddq  %ymm2, %ymm1, %ymm1     /* ymm1 = [a0, a0+a1, a0+a1+a2, total] */

        /* add previous running total and store */
        vpaddq  %ymm0, %ymm1, %ymm1
        vmovdqu %ymm1, (%rdx)
        vpermq  $0xff, %ymm1, %ymm0     /* new running total, in every lane     */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r8
        jnz     .Lblock

.Ltail:
        vmovq   %xmm0, %rax             /* scalar running total                 */
        testq   %rcx, %rcx
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits
