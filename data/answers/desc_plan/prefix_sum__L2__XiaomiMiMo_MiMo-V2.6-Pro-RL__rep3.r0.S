/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * out[i] = sum_{j=0..i} a[j] ,  0 <= i < n   (n >= 1)
 *
 * x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
 * Uses AVX / AVX2 only (vpermq needs AVX2), no AVX-512, no calls.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* ----------------------------------------------------------
         * rdi = n
         * rsi = a
         * rdx = out
         * ---------------------------------------------------------- */
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = q = n >> 2  (full 4-lane vectors) */
        andq    $3, %rdi                /* rdi = r = n & 3   (scalar tail count)   */

        vpxor   %ymm3, %ymm3, %ymm3     /* ymm3 = carry vector (all lanes = 0)     */
        vpxor   %ymm4, %ymm4, %ymm4     /* ymm4 = zero register for blends         */

        testq   %rcx, %rcx
        jz      .Ltail                  /* no full vector: go straight to the tail */

        .p2align 5
.Lvec:
        /* v = a[i..i+3] = [v0, v1, v2, v3] */
        vmovdqu (%rsi), %ymm0

        /* up1(v) = [0, v0, v1, v2]  (shift lanes up by 1, zero the lowest lane) */
        vpermq  $0x93, %ymm0, %ymm1     /* [v3, v0, v1, v2]                        */
        vblendpd $1, %ymm4, %ymm1, %ymm1/* lane 0 <- 0                             */
        vpaddq  %ymm1, %ymm0, %ymm0     /* y = [v0, v0+v1, v1+v2, v2+v3]           */

        /* up2(y) = [0, 0, y0, y1]  (shift lanes up by 2, zero the two lowest)    */
        vpermq  $0x4E, %ymm0, %ymm2     /* [y2, y3, y0, y1]                        */
        vblendpd $3, %ymm4, %ymm2, %ymm2/* lanes 0,1 <- 0                          */
        vpaddq  %ymm2, %ymm0, %ymm0     /* local inclusive scan:
                                         * [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]      */

        vpaddq  %ymm3, %ymm0, %ymm0     /* add the running carry (all lanes equal) */
        vmovdqu %ymm0, (%rdx)           /* out[i..i+3]                             */
        vpermq  $0xFF, %ymm0, %ymm3     /* new carry = broadcast of lane 3         */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Ltail:
        /* r8 = sum of all fully processed elements (lane 0 of ymm3).            */
        vmovq   %xmm3, %r8
        testq   %rdi, %rdi
        jz      .Ldone
.Lscalar:
        movq    (%rsi), %r9
        addq    %r9, %r8
        movq    %r8, (%rdx)             /* out[i] = running sum                    */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
