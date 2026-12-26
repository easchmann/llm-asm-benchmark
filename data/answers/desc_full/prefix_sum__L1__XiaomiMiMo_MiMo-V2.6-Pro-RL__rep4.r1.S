/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:  rdi = n , rsi = a , rdx = out
 *
 * Strategy: 8 elements are processed per iteration with AVX2.
 *
 *   For every 256-bit block of four longs a *local* inclusive scan is
 *   computed with two cross-lane shifts (vpermq + vpblendd) and two
 *   paddq:
 *
 *       v          = [x0,     x1,      x2,     x3     ]
 *       v + sh1(v) = [x0,     x0+x1,   x1+x2,  x2+x3  ]   (sh1 = [0,x0,x1,x2])
 *       + sh2      = [x0,     x0+x1,   s0+s2,  s1+s3  ] = [x0, x0+x1, x0+x1+x2, t]
 *
 *   with sh2 = [0, 0, x0, x0+x1] (i.e. lanes 0/1 of the previous result,
 *   shifted up by two qwords).  Lane 3 holds the block total t.
 *
 *   The block totals are broadcast and combined with the running value,
 *   which is kept replicated in all four lanes of ymm15.  The serial
 *   dependency is therefore only two paddq per eight elements.
 *
 *   Any remaining 0..7 elements are finished with a plain scalar loop
 *   using the running sum extracted from ymm15.
 *
 * Only SSE2/AVX/AVX2 instructions are used.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 5
prefix_sum:
        /* ymm3  = permanent zero (fill value for the blend steps)     */
        /* ymm15 = running prefix sum, replicated in all four lanes    */
        vpxor   %ymm3,  %ymm3,  %ymm3
        vpxor   %ymm15, %ymm15, %ymm15

        mov     %rdi, %rcx
        shr     $3, %rcx                 /* rcx = n >> 3 : full groups of 8 */
        xor     %r8d, %r8d               /* r8  = i : element index         */
        test    %rcx, %rcx
        jz      .Ltail

        .p2align 5
.Lloop8:
        /* ---------- load eight input elements ---------- */
        vmovdqu (%rsi,%r8,8), %ymm0            /* v0 = a[i+0..i+3] */
        vmovdqu 32(%rsi,%r8,8), %ymm1          /* v1 = a[i+4..i+7] */

        /* ---------- local inclusive scan of block 0 ---------- */
        vpermq   $0x93, %ymm0, %ymm2           /* [v3,v0,v1,v2]           */
        vpblendd $0x03, %ymm3, %ymm2, %ymm2    /* [  0,v0,v1,v2]          */
        vpaddq   %ymm2, %ymm0, %ymm0           /* [v0, v0+v1, v1+v2, v2+v3] */
        vpermq   $0x40, %ymm0, %ymm2           /* [s0,s0,s0,s1]           */
        vpblendd $0x0F, %ymm3, %ymm2, %ymm2    /* [ 0, 0, s0, s1]         */
        vpaddq   %ymm2, %ymm0, %ymm0           /* lane3 = t0 (block total) */

        /* ---------- local inclusive scan of block 1 ---------- */
        vpermq   $0x93, %ymm1, %ymm2
        vpblendd $0x03, %ymm3, %ymm2, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm1
        vpermq   $0x40, %ymm1, %ymm2
        vpblendd $0x0F, %ymm3, %ymm2, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm1           /* lane3 = t1 (block total) */

        /* ---------- broadcast the two block totals ---------- */
        vpermq   $0xFF, %ymm0, %ymm4           /* ymm4 = t0 in all lanes */
        vpermq   $0xFF, %ymm1, %ymm5           /* ymm5 = t1 in all lanes */

        /* ---------- add the running value and store ---------- */
        vpaddq   %ymm4, %ymm15, %ymm6          /* offset for block 1 = carry + t0 */
        vpaddq   %ymm15, %ymm0, %ymm0          /* out[i+0..i+3] = s0 + carry      */
        vmovdqu  %ymm0, (%rdx,%r8,8)
        vpaddq   %ymm6, %ymm1, %ymm1           /* out[i+4..i+7] = s1 + carry + t0 */
        vmovdqu  %ymm1, 32(%rdx,%r8,8)
        vpaddq   %ymm5, %ymm6, %ymm15          /* carry = carry + t0 + t1         */

        add      $8, %r8
        dec      %rcx
        jnz      .Lloop8

        /* ---------- remainder (0 .. 7 elements) ---------- */
.Ltail:
        vmovq    %xmm15, %rax                  /* rax = running sum */
        cmp      %rdi, %r8
        jge      .Ldone
.LtailLoop:
        add      (%rsi,%r8,8), %rax
        mov      %rax, (%rdx,%r8,8)
        inc      %r8
        cmp      %rdi, %r8
        jl       .LtailLoop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
