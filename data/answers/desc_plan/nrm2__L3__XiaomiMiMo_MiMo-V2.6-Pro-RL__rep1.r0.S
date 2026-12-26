/*
 * double nrm2(long n, const double *x)
 *
 *     nrm2 = sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * SSE2 / AVX / AVX2 only, no external calls, no stack frame, no callee-saved
 * registers used (rbx, rbp, r12-r15 and rsp are left untouched).
 *
 * Algorithm (as planned):
 *   Phase 1 : one AVX2 pass, ssq = sum x[i]^2.  If DBL_MIN < ssq <= DBL_MAX
 *             the naive sum is trustworthy -> result = sqrt(ssq).
 *             Otherwise (0, subnormal, +inf, NaN, i.e. possible overflow or
 *             underflow of the naive sum) fall through.
 *   Phase 2 : second pass, m = max |x[i]|.
 *      - a NaN is impossible here (a NaN input makes ssq NaN, which is sent
 *        through .Lret_sqrt before phase 2 starts);
 *      - m == 0        -> return +0.0;
 *      - m == +inf     -> return +inf (sqrt of ssq);
 *      - m >= DBL_MIN  -> inv = 1/m (one division), outscale = m;
 *      - 0 < m < DBL_MIN (subnormal) -> inv = 2^600, outscale = 2^-600, so
 *        every intermediate stays normal and the rescaling is exact.
 *   Phase 3 : third pass, s = sum (x[i]*inv)^2  (every term in [0,~1], so s
 *             cannot overflow or underflow), result = outscale * sqrt(s).
 *
 * Element counts: stage A  n>>4 blocks of 16 doubles (128 B),
 *                 stage B  8 doubles if n&15 >= 8 (64 B),
 *                 stage C  4 doubles if the rest   >= 4 (32 B),
 *                 stage D  0..3 scalar elements (8 B each).
 *                 Total = 16*(n>>4) + (n&15) = n exactly, and no vector load
 *                 ever crosses the array bound x + 8*n (the big loads are only
 *                 performed when at least that many elements are left).
 * All loads are unaligned-tolerant, so x needs no particular alignment.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        test    %rdi,%rdi
        jle     .Lzero                 /* defensive: n <= 0 -> +0.0 */

/* ---------------------------------------------------------------------
 * Phase 1 : ssq = sum x[i]*x[i]
 * ------------------------------------------------------------------- */
        mov     %rsi,%rax              /* p = x                        */
        mov     %rdi,%rcx
        shr     $4,%rcx                /* n / 16 blocks of 16 elements */
        vxorpd  %ymm0,%ymm0,%ymm0
        vxorpd  %ymm1,%ymm1,%ymm1
        vxorpd  %ymm2,%ymm2,%ymm2
        vxorpd  %ymm3,%ymm3,%ymm3
        test    %rcx,%rcx
        je      .Ls0_b
        .p2align 4
.Ls0_a:
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vmovupd 64(%rax),%ymm6
        vmovupd 96(%rax),%ymm7
        vmulpd  %ymm4,%ymm4,%ymm4
        vmulpd  %ymm5,%ymm5,%ymm5
        vmulpd  %ymm6,%ymm6,%ymm6
        vmulpd  %ymm7,%ymm7,%ymm7
        vaddpd  %ymm4,%ymm0,%ymm0
        vaddpd  %ymm5,%ymm1,%ymm1
        vaddpd  %ymm6,%ymm2,%ymm2
        vaddpd  %ymm7,%ymm3,%ymm3
        add     $128,%rax
        dec     %rcx
        jnz     .Ls0_a
.Ls0_b:
        mov     %rdi,%r8               /* remaining = n & 15          */
        and     $15,%r8
        cmp     $8,%r8
        jb      .Ls0_c
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vmulpd  %ymm4,%ymm4,%ymm4
        vmulpd  %ymm5,%ymm5,%ymm5
        vaddpd  %ymm4,%ymm0,%ymm0
        vaddpd  %ymm5,%ymm1,%ymm1
        add     $64,%rax
        sub     $8,%r8
.Ls0_c:
        cmp     $4,%r8
        jb      .Ls0_d
        vmovupd (%rax),%ymm4
        vmulpd  %ymm4,%ymm4,%ymm4
        vaddpd  %ymm4,%ymm0,%ymm0
        add     $32,%rax
        sub     $4,%r8
.Ls0_d:
        vxorpd  %xmm10,%xmm10,%xmm10   /* scalar tail accumulator      */
        test    %r8,%r8
        je      .Ls0_r
.Ls0_e:
        vmovsd  (%rax),%xmm4
        vmulsd  %xmm4,%xmm4,%xmm4
        vaddsd  %xmm4,%xmm10,%xmm10
        add     $8,%rax
        dec     %r8
        jnz     .Ls0_e
.Ls0_r:
        vaddpd  %ymm1,%ymm0,%ymm0      /* tree reduction of 4 lanes    */
        vaddpd  %ymm3,%ymm2,%ymm2
        vaddpd  %ymm2,%ymm0,%ymm0
        vextractf128 $1,%ymm0,%xmm1
        vaddpd  %xmm1,%xmm0,%xmm0
        vunpckhpd %xmm0,%xmm0,%xmm1
        vaddsd  %xmm1,%xmm0,%xmm0
        vaddsd  %xmm10,%xmm0,%xmm0     /* xmm0.low = ssq               */

        vucomisd .Lc_dmin(%rip),%xmm0  /* ssq ? DBL_MIN                */
        jbe     .Lfb                   /* 0, subnormal or NaN          */
        vucomisd .Lc_dmax(%rip),%xmm0  /* ssq ? DBL_MAX                */
        ja      .Lfb                   /* +inf (overflowed squares)    */
        vsqrtsd %xmm0,%xmm0,%xmm0      /* fast path                    */
        vzeroupper
        ret

/* ---------------------------------------------------------------------
 * Scaled path.  xmm0 here is 0, subnormal, +inf or NaN.
 * ------------------------------------------------------------------- */
.Lfb:
        vucomisd %xmm0,%xmm0
        jp      .Lret_sqrt             /* ssq is NaN -> let sqrt turn it into NaN */

/* ---------------------------------------------------------------------
 * Phase 2 : m = max |x[i]|     (ymm8 = broadcast abs mask)
 * ------------------------------------------------------------------- */
        mov     %rsi,%rax
        mov     %rdi,%rcx
        shr     $4,%rcx
        vxorpd  %ymm0,%ymm0,%ymm0
        vxorpd  %ymm1,%ymm1,%ymm1
        vxorpd  %ymm2,%ymm2,%ymm2
        vxorpd  %ymm3,%ymm3,%ymm3
        vmovupd .Lc_abs256(%rip),%ymm8
        test    %rcx,%rcx
        je      .Lm_b
        .p2align 4
.Lm_a:
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vmovupd 64(%rax),%ymm6
        vmovupd 96(%rax),%ymm7
        vandpd  %ymm8,%ymm4,%ymm4
        vandpd  %ymm8,%ymm5,%ymm5
        vandpd  %ymm8,%ymm6,%ymm6
        vandpd  %ymm8,%ymm7,%ymm7
        vmaxpd  %ymm4,%ymm0,%ymm0
        vmaxpd  %ymm5,%ymm1,%ymm1
        vmaxpd  %ymm6,%ymm2,%ymm2
        vmaxpd  %ymm7,%ymm3,%ymm3
        add     $128,%rax
        dec     %rcx
        jnz     .Lm_a
.Lm_b:
        mov     %rdi,%r8
        and     $15,%r8
        cmp     $8,%r8
        jb      .Lm_c
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vandpd  %ymm8,%ymm4,%ymm4
        vandpd  %ymm8,%ymm5,%ymm5
        vmaxpd  %ymm4,%ymm0,%ymm0
        vmaxpd  %ymm5,%ymm1,%ymm1
        add     $64,%rax
        sub     $8,%r8
.Lm_c:
        cmp     $4,%r8
        jb      .Lm_d
        vmovupd (%rax),%ymm4
        vandpd  %ymm8,%ymm4,%ymm4
        vmaxpd  %ymm4,%ymm0,%ymm0
        add     $32,%rax
        sub     $4,%r8
.Lm_d:
        vxorpd  %xmm10,%xmm10,%xmm10
        test    %r8,%r8
        je      .Lm_r
.Lm_e:
        vmovsd  (%rax),%xmm4
        vandpd  %xmm8,%xmm4,%xmm4      /* low lane of the abs mask     */
        vmaxsd  %xmm4,%xmm10,%xmm10
        add     $8,%rax
        dec     %r8
        jnz     .Lm_e
.Lm_r:
        vmaxpd  %ymm1,%ymm0,%ymm0
        vmaxpd  %ymm3,%ymm2,%ymm2
        vmaxpd  %ymm2,%ymm0,%ymm0
        vextractf128 $1,%ymm0,%xmm1
        vmaxpd  %xmm1,%xmm0,%xmm0
        vunpckhpd %xmm0,%xmm0,%xmm1
        vmaxsd  %xmm1,%xmm0,%xmm0
        vmaxsd  %xmm10,%xmm0,%xmm0     /* xmm0.low = m = max|x[i]|     */

        vxorpd  %xmm1,%xmm1,%xmm1
        vucomisd %xmm1,%xmm0           /* m ? 0.0                      */
        je      .Lzero
        vucomisd .Lc_dmax(%rip),%xmm0
        ja      .Lret_sqrt             /* m = +inf  -> return +inf     */
        vucomisd .Lc_dmin(%rip),%xmm0
        jb      .Lsub                  /* m subnormal                  */
        /* m normal: inv = 1/m, outscale = m                            */
        vmovsd  .Lc_one(%rip),%xmm1
        vdivsd  %xmm0,%xmm1,%xmm1      /* xmm1 = 1.0 / m               */
        vmovapd %xmm0,%xmm9            /* outscale = m                 */
        vbroadcastsd %xmm1,%ymm8       /* ymm8 = inv broadcast         */
        jmp     .Ls1
.Lsub:
        vmovsd  .Lc_p600(%rip),%xmm1   /* 2^600 (exact, no rounding)   */
        vmovsd  .Lc_m600(%rip),%xmm9   /* 2^-600                       */
        vbroadcastsd %xmm1,%ymm8
        /* fall through */

/* ---------------------------------------------------------------------
 * Phase 3 : s = sum (x[i]*inv)^2      (ymm8 = inv)
 * ------------------------------------------------------------------- */
.Ls1:
        mov     %rsi,%rax
        mov     %rdi,%rcx
        shr     $4,%rcx
        vxorpd  %ymm0,%ymm0,%ymm0
        vxorpd  %ymm1,%ymm1,%ymm1
        vxorpd  %ymm2,%ymm2,%ymm2
        vxorpd  %ymm3,%ymm3,%ymm3
        test    %rcx,%rcx
        je      .Ls1_b
        .p2align 4
.Ls1_a:
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vmovupd 64(%rax),%ymm6
        vmovupd 96(%rax),%ymm7
        vmulpd  %ymm8,%ymm4,%ymm4
        vmulpd  %ymm8,%ymm5,%ymm5
        vmulpd  %ymm8,%ymm6,%ymm6
        vmulpd  %ymm8,%ymm7,%ymm7
        vmulpd  %ymm4,%ymm4,%ymm4
        vmulpd  %ymm5,%ymm5,%ymm5
        vmulpd  %ymm6,%ymm6,%ymm6
        vmulpd  %ymm7,%ymm7,%ymm7
        vaddpd  %ymm4,%ymm0,%ymm0
        vaddpd  %ymm5,%ymm1,%ymm1
        vaddpd  %ymm6,%ymm2,%ymm2
        vaddpd  %ymm7,%ymm3,%ymm3
        add     $128,%rax
        dec     %rcx
        jnz     .Ls1_a
.Ls1_b:
        mov     %rdi,%r8
        and     $15,%r8
        cmp     $8,%r8
        jb      .Ls1_c
        vmovupd (%rax),%ymm4
        vmovupd 32(%rax),%ymm5
        vmulpd  %ymm8,%ymm4,%ymm4
        vmulpd  %ymm8,%ymm5,%ymm5
        vmulpd  %ymm4,%ymm4,%ymm4
        vmulpd  %ymm5,%ymm5,%ymm5
        vaddpd  %ymm4,%ymm0,%ymm0
        vaddpd  %ymm5,%ymm1,%ymm1
        add     $64,%rax
        sub     $8,%r8
.Ls1_c:
        cmp     $4,%r8
        jb      .Ls1_d
        vmovupd (%rax),%ymm4
        vmulpd  %ymm8,%ymm4,%ymm4
        vmulpd  %ymm4,%ymm4,%ymm4
        vaddpd  %ymm4,%ymm0,%ymm0
        add     $32,%rax
        sub     $4,%r8
.Ls1_d:
        vxorpd  %xmm10,%xmm10,%xmm10
        test    %r8,%r8
        je      .Ls1_r
.Ls1_e:
        vmovsd  (%rax),%xmm4
        vmulsd  %xmm8,%xmm4,%xmm4       /* low lane of the inv broadcast */
        vmulsd  %xmm4,%xmm4,%xmm4
        vaddsd  %xmm4,%xmm10,%xmm10
        add     $8,%rax
        dec     %r8
        jnz     .Ls1_e
.Ls1_r:
        vaddpd  %ymm1,%ymm0,%ymm0
        vaddpd  %ymm3,%ymm2,%ymm2
        vaddpd  %ymm2,%ymm0,%ymm0
        vextractf128 $1,%ymm0,%xmm1
        vaddpd  %xmm1,%xmm0,%xmm0
        vunpckhpd %xmm0,%xmm0,%xmm1
        vaddsd  %xmm1,%xmm0,%xmm0
        vaddsd  %xmm10,%xmm0,%xmm0      /* xd0.low = s                  */
        vsqrtsd %xmm0,%xmm0,%xmm0       /* sqrt(s)                      */
        vmulsd  %xmm9,%xmm0,%xmm0       /* outscale * sqrt(s)           */
        vzeroupper
        ret

.Lret_sqrt:                             /* xmm0 low = inf or NaN        */
        vsqrtsd %xmm0,%xmm0,%xmm0
        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0,%xmm0,%xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .p2align 5
.Lc_abs256:                             /* |x| mask, 4 lanes            */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.Lc_dmin:                               /* DBL_MIN = 2^-1022            */
        .quad   0x0010000000000000
.Lc_dmax:                               /* DBL_MAX                      */
        .quad   0x7fefffffffffffff
.Lc_one:
        .quad   0x3ff0000000000000
.Lc_p600:                               /* 2^600                        */
        .quad   0x6570000000000000
.Lc_m600:                               /* 2^-600                       */
        .quad   0x1a70000000000000

        .section .note.GNU-stack,"",@progbits
