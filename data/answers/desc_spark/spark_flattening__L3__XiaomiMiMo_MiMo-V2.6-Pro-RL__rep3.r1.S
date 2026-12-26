/* ------------------------------------------------------------------
 *  void spark_flattening(long n, const double *q, double *flat);
 *
 *  Cell j ( -3 <= j <= n+2 ) is stored at q + 56*(j+3), 7 doubles:
 *        +0   density
 *        +8   x-velocity u
 *        +16  y-velocity
 *        +24  z-velocity
 *        +32  pressure p
 *        +40  gamma
 *        +48  internal energy per unit volume
 *
 *  For j = -1 .. n compute
 *      d    = |p(j+1) - p(j-1)|
 *      beta = d / max( |p(j+2) - p(j-2)| , 1e-99 )
 *      z    = d / ( gamma(j) * p(j) )
 *
 *      v(j) = 1                                               if !(u(j+1) < u(j-1))
 *      v(j) = max( clamp01( (0.85 - beta) / (0.85 - 0.75) ),
 *                  min( (0.75 - z) / (0.75 - 0.25), 1 ) )      otherwise
 *
 *  flat[i] = min( v(i-1), v(i), v(i+1) ),   0 <= i < n
 *
 *  Streaming implementation: one pass over j = -1 .. n, keeping the
 *  last two v values.  SSE2 only, no calls, System V AMD64 ABI.
 * ------------------------------------------------------------------ */

        /* ------------------------------------------------------------
         * COMPUTE_V :
         *   in  : %rax = q + 56*(j+3)
         *   out : %xmm3 = v(j)
         *   clobbers %xmm3 - %xmm7  (%xmm0,%xmm1,%xmm2,%xmm8-15 kept)
         * ------------------------------------------------------------ */
        .macro  COMPUTE_V

        /* d = |p(j+1) - p(j-1)|                                        */
        movsd   88(%rax), %xmm3         /* p(j+1)   = 56*(j+4)+32       */
        subsd   -24(%rax), %xmm3        /* p(j-1)   = 56*(j+2)+32       */
        andpd   %xmm2, %xmm3            /* d                            */

        /* den = max( |p(j+2) - p(j-2)| , 1e-99 )                       */
        movsd   144(%rax), %xmm4        /* p(j+2)   = 56*(j+5)+32       */
        subsd   -80(%rax), %xmm4        /* p(j-2)   = 56*(j+1)+32       */
        andpd   %xmm2, %xmm4
        maxsd   %xmm15, %xmm4           /* >= 1e-99                     */

        /* beta = d / den                                               */
        movapd  %xmm3, %xmm5
        divsd   %xmm4, %xmm5            /* beta in %xmm5                */

        /* z = d / (gamma(j) * p(j))                                    */
        movsd   32(%rax), %xmm4         /* p(j)                         */
        mulsd   40(%rax), %xmm4         /* gamma(j) * p(j)              */
        divsd   %xmm4, %xmm3            /* z in %xmm3                   */

        /* if (u(j+1) < u(j-1)) ... else v(j) = 1                       */
        movsd   64(%rax), %xmm4         /* u(j+1) = 56*(j+4)+8          */
        comisd  -48(%rax), %xmm4        /* u(j-1) = 56*(j+2)+8          */
        jae     1f                      /* not smaller -> value 1       */

        /* t1 = clamp01( (0.85 - beta) / (0.85 - 0.75) )                */
        movapd  %xmm8, %xmm6
        subsd   %xmm5, %xmm6            /* 0.85 - beta                  */
        divsd   %xmm10, %xmm6           /* /(0.85-0.75)                 */
        maxsd   %xmm13, %xmm6           /* >= 0                         */
        minsd   %xmm14, %xmm6           /* <= 1                         */

        /* t2 = min( (0.75 - z) / (0.75 - 0.25) , 1 )                   */
        movapd  %xmm9, %xmm7
        subsd   %xmm3, %xmm7            /* 0.75 - z                     */
        divsd   %xmm12, %xmm7           /* /(0.75-0.25)                 */
        minsd   %xmm14, %xmm7           /* capped at 1                  */

        /* v(j) = max(t1, t2)                                           */
        maxsd   %xmm7, %xmm6
        movapd  %xmm6, %xmm3
        jmp     2f

1:      movsd   %xmm14, %xmm3           /* v(j) = 1.0                   */
2:
        .endm

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat                                 */

        /* -------------------- constants ---------------------------- */
        movsd   .Lc085(%rip), %xmm8     /* 0.85                         */
        movsd   .Lc075(%rip), %xmm9     /* 0.75                         */
        movsd   .Lc025(%rip), %xmm11    /* 0.25                         */
        movapd  %xmm8, %xmm10
        subsd   %xmm9, %xmm10           /* 0.85 - 0.75 = 0.10           */
        movapd  %xmm9, %xmm12
        subsd   %xmm11, %xmm12          /* 0.75 - 0.25 = 0.50           */
        xorpd   %xmm13, %xmm13          /* 0.0                          */
        movsd   .Lc1(%rip), %xmm14      /* 1.0                          */
        movsd   .Ltiny(%rip), %xmm15    /* 1e-99                        */
        movsd   .Labs(%rip), %xmm2      /* |x| mask                     */

        /* -------- prefill: v(-1), v(0); %rax -> cell -1 ------------- */
        leaq    112(%rsi), %rax         /* cell j = -1 : q + 56*2       */
        COMPUTE_V
        movapd  %xmm3, %xmm1            /* v(j-1) = v(-1)               */

        addq    $56, %rax               /* cell j = 0                   */
        COMPUTE_V
        movapd  %xmm1, %xmm0            /* v(j-2) = v(-1)               */
        movapd  %xmm3, %xmm1            /* v(j-1) = v(0)                */

        addq    $56, %rax               /* cell j = 1                   */
        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Lloop:
        COMPUTE_V                       /* %xmm3 = v(j)                 */

        /* flat[j-1] = min( v(j-2), v(j-1), v(j) )                      */
        movapd  %xmm0, %xmm4
        minsd   %xmm1, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, (%rdx)
        addq    $8, %rdx

        /* slide window and advance to next j                           */
        movapd  %xmm1, %xmm0            /* v(j-2) = old v(j-1)          */
        movapd  %xmm3, %xmm1            /* v(j-1) = v(j)                */
        addq    $56, %rax
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 3
.Lc085: .quad   0x3FEB333333333333      /* 0.85                         */
.Lc075: .quad   0x3FE8000000000000      /* 0.75                         */
.Lc025: .quad   0x3FD0000000000000      /* 0.25                         */
.Lc1:   .quad   0x3FF0000000000000      /* 1.0                          */
.Ltiny: .double 1e-99
.Labs:  .quad   0x7FFFFFFFFFFFFFFF      /* |x| mask                     */

        .section .note.GNU-stack,"",@progbits
