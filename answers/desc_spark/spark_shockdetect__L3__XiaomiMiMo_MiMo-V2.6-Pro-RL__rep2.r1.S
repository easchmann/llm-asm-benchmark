/*  spark_shockdetect
 *      void spark_shockdetect(long n, const double *q, double tiny,
 *                             long *shock);
 *
 *  q holds n+2 cells numbered -1 .. n (n cells plus one guard cell on
 *  each side), 7 doubles per cell:
 *      0 density   1 x-velocity  2 y-velocity  3 z-velocity
 *      4 pressure  5 gamma       6 internal energy per unit volume
 *  so the byte offset of cell j is 56*(j+1) and value v of cell j
 *  lives at q[7*(j+1)+v].
 *
 *  Cell i (0 <= i < n) is marked as a shock iff both
 *      0.5*|p(i+1)-p(i-1)|   >=   0.5*min(p(i-1),p(i),p(i+1))
 *  and
 *      0.5*(u(i+1)-u(i-1))   <=  -0.1*min(cs(i-1),cs(i),cs(i+1)),
 *  where the sound speed of a cell is cs = sqrt(gamma*p/rho_eff) and
 *  rho_eff = tiny when rho < tiny, rho otherwise, i.e. rho_eff =
 *  max(rho, tiny).
 *
 *  Register usage in the hot loop:
 *      xmm11 = -0.1, xmm12 = |x| mask, xmm13 = 0.5, xmm15 = tiny
 *      xmm1..xmm3 = p, u, cs of cell i-1
 *      xmm4..xmm6 = p, u, cs of cell i
 *      xmm7..xmm9 = p, u, cs of cell i+1 (loaded fresh each iteration)
 *  r8 points at the base of cell i+1, r9 at shock[i].
 */

        .section .note.GNU-stack,"",@progbits

        .text
        .p2align 4
        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
        testq   %rdi, %rdi
        jle     .Ldone

        /* constants */
        movabs  $0x3FE0000000000000, %rax      /* +0.5               */
        movq    %rax, %xmm13
        movabs  $0x7FFFFFFFFFFFFFFF, %rax      /* abs value mask     */
        movq    %rax, %xmm12
        movabs  $0xBFB999999999999A, %rax      /* -0.1               */
        movq    %rax, %xmm11
        movapd  %xmm0, %xmm15                  /* tiny               */

        /* ---- cell i-1 == cell -1 for i == 0 (base q + 0) ---- */
        movsd   0(%rsi), %xmm10                /* rho(-1)            */
        maxsd   %xmm15, %xmm10                 /* rho_eff = max(rho,tiny) */
        movsd   32(%rsi), %xmm1                /* p(-1)              */
        movsd   8(%rsi), %xmm2                 /* u(-1)              */
        movsd   40(%rsi), %xmm14               /* gamma(-1)          */
        mulsd   %xmm1, %xmm14                  /* gamma*p            */
        divsd   %xmm10, %xmm14                 /* (gamma*p)/rho_eff  */
        sqrtsd  %xmm14, %xmm3                  /* cs(-1)             */

        /* ---- cell i == cell 0 for i == 0 (base q + 56) ---- */
        movsd   56(%rsi), %xmm10               /* rho(0)             */
        maxsd   %xmm15, %xmm10                 /* rho_eff            */
        movsd   88(%rsi), %xmm4                /* p(0)               */
        movsd   64(%rsi), %xmm5                /* u(0)               */
        movsd   96(%rsi), %xmm14               /* gamma(0)           */
        mulsd   %xmm4, %xmm14
        divsd   %xmm10, %xmm14
        sqrtsd  %xmm14, %xmm6                  /* cs(0)              */

        leaq    112(%rsi), %r8                 /* base of cell 1     */
        movq    %rdx, %r9                      /* &shock[0]          */

        .p2align 4
.Lloop:
        /* ---- cell i+1, data starts at %r8 ---- */
        movsd   0(%r8), %xmm10                 /* rho(i+1)           */
        maxsd   %xmm15, %xmm10                 /* rho_eff = max(rho,tiny) */
        movsd   32(%r8), %xmm7                 /* p(i+1)             */
        movsd   8(%r8), %xmm8                  /* u(i+1)             */
        movsd   40(%r8), %xmm14                /* gamma(i+1)         */
        mulsd   %xmm7, %xmm14                  /* gamma*p            */
        divsd   %xmm10, %xmm14                 /* / rho_eff          */
        sqrtsd  %xmm14, %xmm9                  /* cs(i+1)            */

        /* ---- condition 1: 0.5*|p(i+1)-p(i-1)| >= 0.5*pmin ---- */
        movapd  %xmm7, %xmm10
        subsd   %xmm1, %xmm10                  /* p(i+1) - p(i-1)    */
        andpd   %xmm12, %xmm10                 /* absolute value     */
        mulsd   %xmm13, %xmm10                 /* lhs1               */
        movapd  %xmm1, %xmm14
        minsd   %xmm4, %xmm14
        minsd   %xmm7, %xmm14                  /* min of 3 pressures */
        mulsd   %xmm13, %xmm14                 /* rhs1 = 0.5*pmin    */
        comisd  %xmm14, %xmm10
        setae   %al                            /* cond1 = lhs1>=rhs1 */

        /* ---- condition 2: 0.5*(u(i+1)-u(i-1)) <= -0.1*csmin ---- */
        movapd  %xmm8, %xmm10
        subsd   %xmm2, %xmm10                  /* u(i+1) - u(i-1)    */
        mulsd   %xmm13, %xmm10                 /* lhs2               */
        movapd  %xmm3, %xmm14
        minsd   %xmm6, %xmm14
        minsd   %xmm9, %xmm14                  /* min of 3 sound sp. */
        mulsd   %xmm11, %xmm14                 /* rhs2 = -0.1*csmin  */
        comisd  %xmm14, %xmm10
        setbe   %cl                            /* cond2 = lhs2<=rhs2 */
        andb    %cl, %al
        movzbl  %al, %eax
        movq    %rax, (%r9)                    /* shock[i] = 0 or 1  */

        /* ---- slide the window: (i-1,i,i+1) -> (i,i+1,i+2) ---- */
        movapd  %xmm4, %xmm1
        movapd  %xmm5, %xmm2
        movapd  %xmm6, %xmm3
        movapd  %xmm7, %xmm4
        movapd  %xmm8, %xmm5
        movapd  %xmm9, %xmm6

        addq    $56, %r8                       /* next cell          */
        addq    $8, %r9                        /* next output entry  */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size spark_shockdetect, .-spark_shockdetect
