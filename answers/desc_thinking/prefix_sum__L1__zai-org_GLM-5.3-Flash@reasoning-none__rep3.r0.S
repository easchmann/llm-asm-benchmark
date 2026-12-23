/*
 * prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]        for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = a, rdx = out
 *
 * Uses AVX2 (256-bit vectors = 4 lanes of 64-bit).
 *
 * Main loop processes 4 elements per iteration:
 *   - inclusive scan of the block via two shuffle/blend/add steps,
 *   - broadcast of the running prefix is added to the block,
 *   - the block total is folded into the running prefix.
 * A scalar loop handles the remaining n mod 4 elements.
 */

        .text
        .p2align 4
        .globl   prefix_sum
        .type    prefix_sum, @function
prefix_sum:
        /* rcx = n % 4 (scalar tail count), r8 = n / 4 (number of blocks) */
        mov      %rdi, %r8
        mov      %rdi, %rcx
        shr      $2, %r8
        and      $3, %rcx

        vpxor    %ymm15, %ymm15, %ymm15   /* zero vector for clearing lanes */
        vpxor    %ymm3, %ymm3, %ymm3      /* running prefix (broadcast) = 0 */

        test     %r8, %r8
        je       .Ltail

.Lvloop:
        /* ymm0 = [a0, a1, a2, a3] */
        vmovdqu  (%rsi), %ymm0

        /* --- step 1: add element shifted right by one 64-bit lane --- */
        vpermq   $0x90, %ymm0, %ymm1      /* [a0, a0, a1, a2] */
        vpblendd $0x03, %ymm15, %ymm1, %ymm1  /* clear 64-bit lane 0 -> [0, a0, a1, a2] */
        vpaddq   %ymm1, %ymm0, %ymm0      /* [a0, a0+a1, a1+a2, a2+a3] */

        /* --- step 2: add element two lanes back, lanes 0/1 cleared --- */
        vpermq   $0x44, %ymm0, %ymm1      /* [s0, s1, s0, s1] */
        vpblendd $0x0f, %ymm15, %ymm1, %ymm1  /* clear lanes 0,1 -> [0, 0, s0, s1] */
        vpaddq   %ymm1, %ymm0, %ymm0      /* inclusive scan:
                                            [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

        /* --- add running prefix, then update it --- */
        vpermq   $0xff, %ymm0, %ymm2      /* broadcast lane 3 = block total */
        vpaddq   %ymm3, %ymm0, %ymm1      /* out block = block scan + prefix */
        vmovdqu  %ymm1, (%rdx)
        vpaddq   %ymm2, %ymm3, %ymm3      /* prefix += block total */
        add      $32, %rsi
        add      $32, %rdx
        dec      %r8
        jne      .Lvloop

.Ltail:
        test     %rcx, %rcx
        je       .Ldone

        /* scalar running prefix: all lanes of ymm3 are equal */
        vextracti128 $0, %ymm3, %xmm0
        vmovq    %xmm0, %r10

.Ltloop:
        add      (%rsi), %r10
        mov      %r10, (%rdx)
        add      $8, %rsi
        add      $8, %rdx
        dec      %rcx
        jne      .Ltloop

.Ldone:
        vzeroupper
        ret
        .size    prefix_sum, .-prefix_sum
