/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Inclusive prefix sum:  out[i] = a[0] + a[1] + ... + a[i]
 *
 * System V AMD64 ABI:  n in %rdi, a in %rsi, out in %rdx
 *
 * Implementation:
 *   - The bulk of the array is processed 8 elements (2 x 256 bit) at a
 *     time with AVX2.  For a 4-wide vector V = [v0 v1 v2 v3] the local
 *     inclusive scan is built from two "shift and add" steps:
 *         T = V + shift_by_1(V)              = [v0, v0+v1, v1+v2, v2+v3]
 *         R = T + shift_by_2(T)              = [v0, v0+v1, v0+v1+v2, v0+..+v3]
 *     where shift_by_1 uses vperm2i128 + vpalignr and shift_by_2 is a
 *     single vperm2i128 (which conveniently yields [0, 0, t0, t1]).
 *   - The running total of all previous elements is kept broadcast in
 *     %ymm0 and simply added to the scanned block.  It is refreshed with
 *     vpermq from lane 3 of the result (that lane holds the block total).
 *   - Up to 3 remaining elements are done with a scalar loop.
 *
 * All arithmetic is 64-bit integer (vpaddq), i.e. signed wrap-around.
 * No other function is called.
 */

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    /* %rdi = n, %rsi = a, %rdx = out */
    xorl    %eax, %eax              /* scalar running sum (used by tail) */
    vpxor   %ymm0, %ymm0, %ymm0     /* broadcast running sum, starts at 0 */

    movq    %rdi, %r9
    andq    $3, %r9                 /* %r9 = n & 3 = # of scalar tail elems */
    shrq    $2, %rdi                /* %rdi = number of 4-wide blocks */
    jz      .Ltail                  /* n < 4: nothing to vectorize */

    movq    %rdi, %rcx
    andq    $1, %rdi                /* %rdi = 1 iff one leftover 4-wide block */
    shrq    $1, %rcx                /* %rcx = number of 8-wide iterations */
    jz      .Lsingle

    .p2align 4
.Lloop8:
    vmovdqu (%rsi), %ymm1           /* block A = a[i..i+3]   */
    vmovdqu 32(%rsi), %ymm2         /* block B = a[i+4..i+7] */
    addq    $64, %rsi

    /* ---- local inclusive scan of block A ---- */
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm3   /* [0, 0, A0, A1] */
    vpalignr   $8,  %ymm3, %ymm1, %ymm4     /* [0, A0, A1, A2] */
    vpaddq     %ymm4, %ymm1, %ymm5          /* [A0, A0+A1, A1+A2, A2+A3] */
    vperm2i128 $0x08, %ymm5, %ymm5, %ymm6   /* [0, 0, t0, t1] */
    vpaddq     %ymm6, %ymm5, %ymm5          /* [A0, A0+A1, A0+..+A2, A0+..+A3] */

    /* ---- local inclusive scan of block B ---- */
    vperm2i128 $0x08, %ymm2, %ymm2, %ymm7   /* [0, 0, B0, B1] */
    vpalignr   $8,  %ymm7, %ymm2, %ymm8     /* [0, B0, B1, B2] */
    vpaddq     %ymm8, %ymm2, %ymm9          /* [B0, B0+B1, B1+B2, B2+B3] */
    vperm2i128 $0x08, %ymm9, %ymm9, %ymm10  /* [0, 0, u0, u1] */
    vpaddq     %ymm10, %ymm9, %ymm9         /* local prefix sums of B */

    /* ---- add the running total, store, update the running total ---- */
    vpaddq     %ymm0, %ymm5, %ymm5
    vmovdqu    %ymm5, (%rdx)
    vpermq     $0xFF, %ymm5, %ymm0          /* %ymm0 = broadcast(A total + acc) */

    vpaddq     %ymm0, %ymm9, %ymm9
    vmovdqu    %ymm9, 32(%rdx)
    vpermq     $0xFF, %ymm9, %ymm0          /* %ymm0 = broadcast(B total + acc) */

    addq       $64, %rdx
    decq       %rcx
    jnz        .Lloop8

    testq      %rdi, %rdi                  /* odd number of 4-wide blocks? */
    jz         .Lvec_done

.Lsingle:
    /* one leftover 4-wide block */
    vmovdqu (%rsi), %ymm1
    addq    $32, %rsi
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm3
    vpalignr   $8,  %ymm3, %ymm1, %ymm4
    vpaddq     %ymm4, %ymm1, %ymm5
    vperm2i128 $0x08, %ymm5, %ymm5, %ymm6
    vpaddq     %ymm6, %ymm5, %ymm5
    vpaddq     %ymm0, %ymm5, %ymm5
    vmovdqu    %ymm5, (%rdx)
    addq       $32, %rdx
    vpermq     $0xFF, %ymm5, %ymm0

.Lvec_done:
    vmovq   %xmm0, %rax             /* bring running sum into %rax for the tail */

.Ltail:
    testq   %r9, %r9
    jz      .Lout
.Ltail_loop:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Ltail_loop

.Lout:
    vzeroupper                      /* be nice to SSE-using callers */
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
