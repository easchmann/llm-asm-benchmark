/*
 * double nrm2(long n, const double *x);
 *
 * Returns sqrt( x[0]^2 + ... + x[n-1]^2 ).
 *
 * Implementation notes:
 *   - Two SIMD (AVX2, 256-bit) passes over the data:
 *       pass 1:  m  = max_i |x[i]|           (also detects NaN)
 *       pass 2:  s  = sum_i (x[i]/m)^2
 *     result = m * sqrt(s)
 *   - The scaling makes the computation immune to intermediate overflow
 *     and underflow (huge/tiny inputs are handled correctly), while for
 *     ordinary inputs the result equals the naive sum of squares to within
 *     a couple of ulp.
 *   - Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 *   - System V AMD64 ABI: n in %rdi, x in %rsi, result in %xmm0.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        testq   %rdi, %rdi
        jle     .Lret0

/* ------------------------------------------------------------------ *
 * Pass 1 : m = max |x[i]| , plus NaN detection
 * ------------------------------------------------------------------ */
        vpxor   %ymm1, %ymm1, %ymm1             /* NaN mask accumulator   */
        vxorpd  %ymm2, %ymm2, %ymm2             /* max |x| , 4 lanes      */
        xorl    %r8d, %r8d                      /* NaN flag (scalar tail) */
        movq    %rsi, %rdx
        movq    %rdi, %rcx

        cmpq    $4, %rcx
        jb      .Lp1_tail

        .p2align 4
.Lp1_loop:
        vmovupd (%rdx), %ymm3
        vcmppd  $3, %ymm3, %ymm3, %ymm0         /* UNORD -> NaN lanes     */
        vpor    %ymm0, %ymm1, %ymm1
        vandpd  .Labs256(%rip), %ymm3, %ymm3    /* |x|                    */
        vmaxpd  %ymm3, %ymm2, %ymm2
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lp1_loop

.Lp1_tail:
        vxorpd  %xmm6, %xmm6, %xmm6             /* scalar max |x|         */
.Lp1_tail_loop:
        testq   %rcx, %rcx
        je      .Lp1_fold
        movsd   (%rdx), %xmm3
        ucomisd %xmm3, %xmm3
        setp    %r9b
        orb     %r9b, %r8b                      /* NaN flag               */
        vandpd  .Labs128(%rip), %xmm3, %xmm3
        vmaxsd  %xmm3, %xmm6, %xmm6
        addq    $8, %rdx
        decq    %rcx
        jmp     .Lp1_tail_loop

.Lp1_fold:
        vextractf128 $1, %ymm2, %xmm3
        vmaxpd  %xmm2, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm4
        vmaxsd  %xmm3, %xmm4, %xmm0             /* max of 4 lanes         */
        vmaxsd  %xmm6, %xmm0, %xmm0             /* merge with scalar tail */

        vptest  %ymm1, %ymm1
        setnz   %r9b
        orb     %r8b, %r9b
        jne     .LretNaN

        movq    %xmm0, %rax
        testq   %rax, %rax
        je      .Lret0                          /* all zeros -> 0.0 */
        movabs  $0x7FF0000000000000, %r8
        movq    %rax, %r9
        andq    %r8, %r9
        cmpq    %r8, %r9
        je      .LretInf                        /* infinite element -> +inf */

/* ------------------------------------------------------------------ *
 * Pass 2 : s = sum (x[i]/m)^2
 * ------------------------------------------------------------------ */
        vbroadcastsd %xmm0, %ymm0               /* m in every lane        */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %rsi, %rdx
        movq    %rdi, %rcx

        cmpq    $8, %rcx
        jb      .Lp2_rest

        .p2align 4
.Lp2_loop:
        vmovupd (%rdx), %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd 32(%rdx), %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lp2_loop

.Lp2_rest:
        cmpq    $4, %rcx
        jb      .Lp2_tail
        vmovupd (%rdx), %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $32, %rdx
        subq    $4, %rcx

.Lp2_tail:
        vxorpd  %xmm8, %xmm8, %xmm8
        testq   %rcx, %rcx
        je      .Lp2_fold
.Lp2_tail_loop:
        movsd   (%rdx), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm8, %xmm8
        addq    $8, %rdx
        decq    %rcx
        jne     .Lp2_tail_loop

.Lp2_fold:
        vaddpd  %ymm3, %ymm4, %ymm3
        vextractf128 $1, %ymm3, %xmm2
        vaddpd  %xmm2, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm8, %xmm3, %xmm3             /* s                       */
        vsqrtsd %xmm3, %xmm3, %xmm2             /* sqrt(s)                 */
        vmulsd  %xmm2, %xmm0, %xmm0             /* m * sqrt(s)             */
        vzeroupper
        ret

/* ------------------------------------------------------------------ *
 * Special results
 * ------------------------------------------------------------------ */
.LretNaN:
        movabs  $0x7FF8000000000000, %rax
        movq    %rax, %xmm0
        vzeroupper
        ret

.LretInf:
        movabs  $0x7FF0000000000000, %rax
        movq    %rax, %xmm0
        vzeroupper
        ret

.Lret0:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align 32
.Labs128:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 32
.Labs256:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
