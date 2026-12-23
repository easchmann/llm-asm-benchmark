/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:  rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Memory layout (per the problem statement):
 *   q holds the state of cells -1 .. n  (n+2 cells), 7 doubles per cell,
 *   value v of cell j lives at q[7*(j+1)+v]:
 *       +0   density
 *       +8   x-velocity
 *       +16  y-velocity
 *       +24  z-velocity
 *       +32  pressure
 *       +40  gamma
 *       +48  internal energy / volume
 *   => cell j starts at q + 56*(j+1).
 *
 * For cell i we use cells i-1, i, i+1.  With
 *   rax = q + 56*i            (pointer to cell i-1)
 * cell i-1 is at 0(%rax), cell i at 56(%rax), cell i+1 at 112(%rax).
 *
 * c_j  = sqrt(gamma_j * p_j / max(rho_j, tiny))
 * pmin = min(p_{i-1}, p_i, p_{i+1})
 * cmin = min(c_{i-1}, c_i, c_{i+1})
 * D    = 0.5*(u_{i+1} - u_{i-1})
 * G    = |0.5*(p_{i+1} - p_{i-1})|
 *
 * shock[i] = 1  iff  G >= 0.5*pmin  and  D <= -0.1*cmin,  else 0.
 *
 * Only caller-saved registers and SSE2 are used; no calls are made.
 */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
.Lnegtenth:
        .double -0.1

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        movsd   %xmm0, %xmm15           /* xmm15 = tiny                       */
        movq    %rdx, %r8               /* r8    = shock output pointer       */
        testq   %rdi, %rdi
        jle     .Ldone
        movq    %rsi, %rax              /* rax   = pointer to cell i-1        */

        .p2align 4
.Lloop:
        /* ---- cell i-1 ------------------------------------------------ */
        movsd   0(%rax), %xmm1          /* rho[i-1]                          */
        movsd   8(%rax), %xmm10         /* u  [i-1]                          */
        movsd   32(%rax), %xmm4         /* p  [i-1]                          */
        movsd   40(%rax), %xmm7         /* gam[i-1]                          */

        /* ---- cell i -------------------------------------------------- */
        movsd   56(%rax), %xmm2         /* rho[i]                            */
        movsd   88(%rax), %xmm5         /* p  [i]                            */
        movsd   96(%rax), %xmm8         /* gam[i]                            */

        /* ---- cell i+1 ------------------------------------------------ */
        movsd   112(%rax), %xmm3        /* rho[i+1]                          */
        movsd   120(%rax), %xmm11       /* u  [i+1]                          */
        movsd   144(%rax), %xmm6        /* p  [i+1]                          */
        movsd   152(%rax), %xmm9        /* gam[i+1]                          */

        /* ---- den_j = max(rho_j, tiny) -------------------------------- */
        maxsd   %xmm15, %xmm1           /* xmm1 = max(rho[i-1], tiny)        */
        maxsd   %xmm15, %xmm2           /* xmm2 = max(rho[i],   tiny)        */
        maxsd   %xmm15, %xmm3           /* xmm3 = max(rho[i+1], tiny)        */

        /* ---- c_j = sqrt(gamma_j*p_j / den_j) ------------------------- */
        movapd  %xmm7, %xmm12
        mulsd   %xmm4, %xmm12           /* gamma[i-1] * p[i-1]               */
        divsd   %xmm1, %xmm12
        sqrtsd  %xmm12, %xmm12          /* c[i-1]                            */

        movapd  %xmm8, %xmm13
        mulsd   %xmm5, %xmm13           /* gamma[i] * p[i]                   */
        divsd   %xmm2, %xmm13
        sqrtsd  %xmm13, %xmm13          /* c[i]                              */

        movapd  %xmm9, %xmm14
        mulsd   %xmm6, %xmm14           /* gamma[i+1] * p[i+1]               */
        divsd   %xmm3, %xmm14
        sqrtsd  %xmm14, %xmm14          /* c[i+1]                            */

        /* ---- pmin, cmin ---------------------------------------------- */
        movapd  %xmm4, %xmm1
        minsd   %xmm5, %xmm1
        minsd   %xmm6, %xmm1            /* pmin in xmm1                      */

        movapd  %xmm12, %xmm2
        minsd   %xmm13, %xmm2
        minsd   %xmm14, %xmm2           /* cmin in xmm2                      */

        /* ---- G = |0.5*(p[i+1]-p[i-1])| ------------------------------- */
        movapd  %xmm6, %xmm3
        subsd   %xmm4, %xmm3            /* dp  = p[i+1]-p[i-1]               */
        movapd  %xmm4, %xmm5
        subsd   %xmm6, %xmm5            /* -dp = p[i-1]-p[i+1]               */
        maxsd   %xmm5, %xmm3            /* |dp|                              */
        mulsd   .Lhalf(%rip), %xmm3     /* G                                 */

        /* ---- 0.5*pmin ------------------------------------------------- */
        mulsd   .Lhalf(%rip), %xmm1

        /* ---- D = 0.5*(u[i+1]-u[i-1]) --------------------------------- */
        subsd   %xmm10, %xmm11          /* u[i+1]-u[i-1]                     */
        mulsd   .Lhalf(%rip), %xmm11    /* D                                 */

        /* ---- -0.1*cmin  (== -(0.1*cmin) in IEEE) ---------------------- */
        mulsd   .Lnegtenth(%rip), %xmm2

        /* ---- shock[i] = (G >= 0.5*pmin) && (D <= -0.1*cmin) ----------- */
        comisd  %xmm1, %xmm3            /* compare G  vs 0.5*pmin            */
        setae   %cl                     /* G >= 0.5*pmin  (CF = 0)           */
        comisd  %xmm2, %xmm11           /* compare D  vs -0.1*cmin           */
        setbe   %dl                     /* D <= -0.1*cmin (CF=1 or ZF=1)     */
        andb    %dl, %cl
        movzbq  %cl, %rcx
        movq    %rcx, (%r8)

        /* ---- next cell ------------------------------------------------ */
        addq    $56, %rax
        addq    $8, %r8
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
