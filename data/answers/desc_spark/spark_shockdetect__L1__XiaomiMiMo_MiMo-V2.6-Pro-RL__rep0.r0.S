/*  ===================================================================
 *  spark_shockdetect
 *
 *  void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 *  System V AMD64 ABI:
 *      %rdi = n        %rsi = q        %xmm0 = tiny        %rdx = shock
 *
 *  Layout of q[]: (n+2) cells, numbered -1 .. n, 7 doubles per cell,
 *      0: rho, 1: u (x-velocity), 2: v, 3: w, 4: p, 5: gamma, 6: e,
 *  cell j begins at byte offset 56*(j+1) from q.
 *
 *  For j = -1 .. n :  c[j] = sqrt(gamma[j]*p[j] / max(rho[j], tiny))
 *  For i = 0 .. n-1:
 *      pmin  = min(p[i-1], p[i], p[i+1])
 *      cmin  = min(c[i-1], c[i], c[i+1])
 *      div   = 0.5*(u[i+1] - u[i-1])
 *      grad  = |0.5*(p[i+1] - p[i-1])|
 *      shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div) ? 1 : 0
 *
 *  Implementation notes
 *    *  %rax points at cell (i-1) while processing i, i.e. it walks
 *       56 bytes per iteration, so cell i-1/i/i+1 are at
 *       %rax+0 / %rax+56 / %rax+112.
 *    *  The sound speeds of the three neighbours are kept in a rolling
 *       register window  xmm12 = c[i-1], xmm13 = c[i], xmm14 = c[i+1],
 *       hence exactly (n+2) divisions/square roots are executed and the
 *       whole function needs only registers (no stack, no calls).
 *    *  Every arithmetic step is performed in the order written in the
 *       specification (gamma*p, max, division, sqrt, then the 0.5/0.1
 *       scaling) so the results are bit-identical to the plain C code.
 *  =================================================================== */

        .file   "spark_shockdetect.S"
        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

        .p2align 4
spark_shockdetect:
        testq   %rdi, %rdi              /* n < 1 -> nothing to do      */
        jle     .Ldone

        movq    %rsi, %rax              /* %rax = q (cell -1)          */
        movq    %rdx, %r8               /* %r8  = &shock[i]            */
        movq    %rdi, %rcx              /* %rcx = remaining iterations */

        /* ---------------- loop invariant constants ------------------ */
        movsd   .Lhalf(%rip), %xmm9     /* 0.5                         */
        movsd   .Ltenth(%rip), %xmm10   /* 0.1                         */
        pcmpeqd %xmm11, %xmm11
        psrlq   $1, %xmm11              /* 0x7fff...ff  (abs mask)     */
        pcmpeqd %xmm15, %xmm15
        psllq   $63, %xmm15             /* 0x8000...00  (sign mask)    */
        movaps  %xmm0, %xmm8            /* tiny                        */

        /* ---------------- c[-1] ------------------------------------ */
        movsd   40(%rax), %xmm2         /* gamma[-1]                   */
        movsd   32(%rax), %xmm1         /* p[-1]                       */
        mulsd   %xmm1, %xmm2            /* gamma * p                   */
        movsd   (%rax), %xmm0           /* rho[-1]                     */
        maxsd   %xmm8, %xmm0            /* max(rho, tiny)              */
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm12           /* c[-1]                       */

        /* ---------------- c[0]  ------------------------------------ */
        movsd   96(%rax), %xmm2         /* gamma[0]                    */
        movsd   88(%rax), %xmm1         /* p[0]                        */
        mulsd   %xmm1, %xmm2            /* gamma * p                   */
        movsd   56(%rax), %xmm0         /* rho[0]                      */
        maxsd   %xmm8, %xmm0            /* max(rho, tiny)              */
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm13           /* c[0]                        */

        .p2align 4
.Lloop:
        /* =============== p[i+1] and c[i+1] ========================= */
        movsd   144(%rax), %xmm7        /* p[i+1]                      */
        movsd   152(%rax), %xmm2        /* gamma[i+1]                  */
        mulsd   %xmm7, %xmm2            /* gamma * p                   */
        movsd   112(%rax), %xmm0        /* rho[i+1]                    */
        maxsd   %xmm8, %xmm0            /* max(rho, tiny)              */
        divsd   %xmm0, %xmm2            /* (gamma*p)/max(rho,tiny)     */
        sqrtsd  %xmm2, %xmm14           /* c[i+1]                      */

        /* =============== pmin = min(p[i-1],p[i],p[i+1]) ============ */
        movsd   32(%rax), %xmm0         /* p[i-1]                      */
        minsd   88(%rax), %xmm0         /* p[i]                        */
        minsd   %xmm7, %xmm0            /* pmin                        */

        /* =============== grad = |0.5*(p[i+1]-p[i-1])| ============= */
        subsd   32(%rax), %xmm7         /* p[i+1] - p[i-1]             */
        mulsd   %xmm9, %xmm7            /* * 0.5                       */
        andpd   %xmm11, %xmm7           /* grad = |...|                */

        /* =============== grad >= 0.5*pmin  (flags -> %r9b) ========= */
        mulsd   %xmm9, %xmm0            /* 0.5 * pmin                  */
        ucomisd %xmm0, %xmm7            /* grad ? 0.5*pmin             */
        setae   %r9b                    /* 1 iff grad >= 0.5*pmin      */

        /* =============== cmin and -(0.1*cmin) ====================== */
        minsd   %xmm13, %xmm12          /* min(c[i-1], c[i])           */
        minsd   %xmm14, %xmm12          /* cmin                        */
        mulsd   %xmm10, %xmm12          /* 0.1 * cmin                  */
        xorpd   %xmm15, %xmm12          /* -(0.1*cmin)                 */

        /* =============== div = 0.5*(u[i+1]-u[i-1]) ================= */
        movsd   120(%rax), %xmm0        /* u[i+1]                      */
        subsd   8(%rax), %xmm0          /* u[i+1] - u[i-1]             */
        mulsd   %xmm9, %xmm0            /* div                         */

        /* =============== -(0.1*cmin) >= div  (flags -> %r10b) ====== */
        ucomisd %xmm0, %xmm12           /* -(0.1*cmin) ? div           */
        setae   %r10b                   /* 1 iff -(0.1*cmin) >= div    */

        /* =============== shock[i] ================================= */
        andb    %r10b, %r9b             /* both conditions             */
        movzbl  %r9b, %r9d
        movq    %r9, (%r8)              /* shock[i] = 0 or 1           */

        /* =============== next cell / next element ================== */
        movaps  %xmm13, %xmm12          /* c[i-1] <- c[i]              */
        movaps  %xmm14, %xmm13          /* c[i]   <- c[i+1]            */
        addq    $56, %rax               /* next triad of cells         */
        addq    $8, %r8                 /* next shock element          */
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 3
.Lhalf:                         /* 0.5 */
        .double 0.5
.Ltenth:                        /* 0.1 */
        .double 0.1
