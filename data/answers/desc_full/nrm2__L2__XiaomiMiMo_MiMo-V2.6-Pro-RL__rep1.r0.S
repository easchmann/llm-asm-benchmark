/*
 * double nrm2(long n, const double *x)
 *
 *   ||x||_2 = sqrt( sum_{i=0}^{n-1} x[i]^2 )
 *
 * x86-64 / System V ABI:  n -> %rdi,  x -> %rsi,  result -> %xmm0
 * GNU as, AT&T syntax, SSE2 only (a subset of the permitted ISA).
 * No external calls are made.
 *
 * Strategy
 * --------
 * Fast path: accumulate the squares x[i]*x[i] in two vector accumulators
 * and finish with one square root.
 *
 * The plain sum of squares can overflow (or underflow to zero) even when the
 * norm itself is perfectly representable.  In that case - and when the input
 * contains NaN / Inf - the computation is redone in a scaled form
 *
 *      max|x| * sqrt( sum ( x[i] / max|x| )^2 )
 *
 * which is immune to over-/underflow and keeps the standard NaN/Inf results.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        movq    %rsi, %r8               /* keep the base pointer            */

        pcmpeqd %xmm2, %xmm2
        psrlq   $1, %xmm2               /* 0x7fff..ff : clear the sign bit  */

        pxor    %xmm0, %xmm0            /* sum accumulator A                */
        pxor    %xmm1, %xmm1            /* sum accumulator B                */
        pxor    %xmm3, %xmm3            /* max |x[i]|                       */

        movq    %rdi, %rcx              /* rcx = n                          */
        cmpq    $4, %rcx
        jb      .Llt4

        .p2align 4
.Lmain:
        movupd  (%rsi), %xmm4           /* x[i], x[i+1]                     */
        movupd  16(%rsi), %xmm5         /* x[i+2], x[i+3]                   */
        addq    $32, %rsi
        movaps  %xmm4, %xmm6
        movaps  %xmm5, %xmm7
        andpd   %xmm2, %xmm6            /* |x|                              */
        andpd   %xmm2, %xmm7
        maxpd   %xmm6, %xmm3            /* m = max(m, |x|) - no NaN here    */
        maxpd   %xmm7, %xmm3
        mulpd   %xmm4, %xmm4            /* squares                          */
        mulpd   %xmm5, %xmm5
        addpd   %xmm4, %xmm0
        addpd   %xmm5, %xmm1
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lmain

.Llt4:
        cmpq    $2, %rcx
        jb      .Lodd
        movupd  (%rsi), %xmm4           /* one pair left                    */
        addq    $16, %rsi
        movaps  %xmm4, %xmm6
        andpd   %xmm2, %xmm6
        maxpd   %xmm6, %xmm3
        mulpd   %xmm4, %xmm4
        addpd   %xmm4, %xmm0
        subq    $2, %rcx
.Lodd:
        testq   %rcx, %rcx
        jz      .Lreduce
        movsd   (%rsi), %xmm4           /* one element left (hi lane = 0)   */
        movaps  %xmm4, %xmm6
        andpd   %xmm2, %xmm6
        maxpd   %xmm6, %xmm3
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm0

.Lreduce:
        /* horizontal combination */
        addpd   %xmm1, %xmm0            /* [a+b, c+d]                       */
        movaps  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0            /* sum of all squares               */
        movaps  %xmm3, %xmm1
        unpckhpd %xmm1, %xmm1
        maxsd   %xmm1, %xmm3            /* max |x[i]|                       */

        /* Everything is fine if 0 <= sum < +inf, except that sum == 0 with
           non-zero input indicates underflow of the squares.               */
        movsd   .Linf(%rip), %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Lscaled                /* overflow:  sum == +inf           */
        jp      .Lscaled                /* a NaN is present                 */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jne     .Ldone                  /* 0 < sum < +inf                   */
        ucomisd %xmm1, %xmm3
        ja      .Lscaled                /* sum == 0 but some x != 0         */
.Ldone:
        sqrtsd  %xmm0, %xmm0
        ret

/*
 * Overflow / underflow / NaN / Inf safe path:  scaled accumulation.
 */
        .p2align 4
.Lscaled:
        testq   %rdi, %rdi
        jle     .Lzero                  /* safety for n <= 0                */

        xorpd   %xmm2, %xmm2            /* scale = 0.0                      */
        pcmpeqd %xmm5, %xmm5
        psrlq   $1, %xmm5               /* abs mask                         */
        movq    %r8, %rsi
        movq    %rdi, %rcx
.Lscale:
        movsd   (%rsi), %xmm4
        addq    $8, %rsi
        ucomisd %xmm4, %xmm4
        jp      .Lnan                   /* x[i] is NaN -> NaN               */
        andpd   %xmm5, %xmm4            /* |x[i]|                           */
        maxsd   %xmm4, %xmm2            /* scale = max(scale, |x[i]|)       */
        decq    %rcx
        jnz     .Lscale

        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm2
        je      .Lzero                  /* all x[i] == 0 -> 0.0             */
        movsd   .Linf(%rip), %xmm1
        ucomisd %xmm1, %xmm2
        jae     .Linfret                /* some x[i] == +/-Inf -> +Inf      */

        /* 0 < scale < +Inf:  scale * sqrt( sum (x[i]/scale)^2 )            */
        movapd  %xmm2, %xmm7
        unpcklpd %xmm7, %xmm7           /* [scale, scale]                   */
        movq    %r8, %rsi
        movq    %rdi, %rcx
        pxor    %xmm0, %xmm0
        cmpq    $2, %rcx
        jb      .Lstail
        .p2align 4
.Lsloop:
        movupd  (%rsi), %xmm4
        addq    $16, %rsi
        divpd   %xmm7, %xmm4            /* x / scale                        */
        mulpd   %xmm4, %xmm4
        addpd   %xmm4, %xmm0
        subq    $2, %rcx
        cmpq    $2, %rcx
        jae     .Lsloop
.Lstail:
        testq   %rcx, %rcx
        jz      .Lfinal
        movsd   (%rsi), %xmm4
        divsd   %xmm7, %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm0
.Lfinal:
        movaps  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0            /* ssq, between 1 and n             */
        sqrtsd  %xmm0, %xmm0
        mulsd   %xmm2, %xmm0            /* scale * sqrt(ssq)                */
        ret

.Lzero:
        xorpd   %xmm0, %xmm0
        ret
.Lnan:
        movsd   .Lqnan(%rip), %xmm0
        ret
.Linfret:
        movsd   .Linf(%rip), %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align 16
.Linf:
        .quad   0x7ff0000000000000      /* +Inf                             */
        .quad   0x7ff0000000000000
.Lqnan:
        .quad   0x7ff8000000000000      /* quiet NaN                        */
        .quad   0x7ff8000000000000

        .section .note.GNU-stack,"",@progbits
