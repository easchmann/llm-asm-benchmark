/*
 * spark_riemann(n, qm, qp, shock, hybrid, tiny, flux)
 *
 * HLLC / HLLE flux through faces f = 0 .. n.
 * x86-64 System V, SSE2 only, no external calls.
 *
 * Stack frame layout (offsets from %rsp):
 *   ---- left state (qp[7*f ..], i.e. cell f-1 right-face state) ----
 *     0  rhoL     8  uL      16  vL     24  wL
 *    32  pL      40  EL     48  FL0    56  FL1
 *    64  FL2     72  FL3    80  FL4    88  cL
 *    96  SL
 *   ---- right state (qm[7*(f+1) ..], i.e. cell f left-face state) ----
 *   104  rhoR   112  uR     120  vR    128  wR
 *   136  pR     144  ER     152  FR0   160  FR1
 *   168  FR2    176  FR3    184  FR4   192  cR
 *   200  SR     208  tiny   216  qs    224  ps
 */

        .section        .rodata
        .align  8
.Lhalf:
        .double 0.5
.Lone:
        .double 1.0

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x110, %rsp

        movsd   %xmm0, 208(%rsp)        /* tiny                 */
        leaq    1(%rdi), %r10           /* faces to do: n+1     */
        movq    %rdx, %r12              /* qp (left trace)      */
        leaq    56(%rsi), %r13          /* qm+56 (right trace)  */
        movq    %r9, %r14               /* flux pointer         */
        movq    %rcx, %r15              /* shock pointer        */

        .p2align 4
.Lloop:
        /* ---------------------------------------------------------- */
        /* left state:  rho, u, v, w, p, gamma, e                      */
        /* ---------------------------------------------------------- */
        movsd   0(%r12), %xmm1          /* rhoL  */
        movsd   8(%r12), %xmm2          /* uL    */
        movsd   16(%r12), %xmm3         /* vL    */
        movsd   24(%r12), %xmm4         /* wL    */
        movsd   32(%r12), %xmm5         /* pL    */
        movsd   40(%r12), %xmm6         /* gammaL*/
        movsd   48(%r12), %xmm7         /* eL    */

        /* tiny guard: 0 < x < tiny  => zero flux  (inputs are positive) */
        movsd   208(%rsp), %xmm0
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        ucomisd %xmm0, %xmm5
        jb      .Lzero

        /* cL = sqrt(gamma*p/rho) */
        movsd   %xmm6, %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm1, %xmm8
        sqrtsd  %xmm8, %xmm8
        movsd   %xmm8, 88(%rsp)

        /* EL = 0.5*rho*(u^2+v^2+w^2) + e */
        movsd   %xmm2, %xmm9
        mulsd   %xmm9, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm4, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm1, %xmm9
        mulsd   .Lhalf(%rip), %xmm9
        addsd   %xmm7, %xmm9            /* EL */
        movsd   %xmm9, 40(%rsp)

        movsd   %xmm1, 0(%rsp)          /* rhoL */
        movsd   %xmm2, 8(%rsp)          /* uL   */
        movsd   %xmm3, 16(%rsp)         /* vL   */
        movsd   %xmm4, 24(%rsp)         /* wL   */
        movsd   %xmm5, 32(%rsp)         /* pL   */

        /* physical flux left */
        movsd   %xmm1, %xmm10
        mulsd   %xmm2, %xmm10           /* FL0 = rho*u        */
        movsd   %xmm10, 48(%rsp)
        movsd   %xmm2, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   %xmm5, %xmm11           /* FL1 = rho*u*u + p  */
        movsd   %xmm11, 56(%rsp)
        movsd   %xmm3, %xmm11
        mulsd   %xmm10, %xmm11          /* FL2 = rho*u*v      */
        movsd   %xmm11, 64(%rsp)
        movsd   %xmm4, %xmm11
        mulsd   %xmm10, %xmm11          /* FL3 = rho*u*w      */
        movsd   %xmm11, 72(%rsp)
        addsd   %xmm5, %xmm9            /* EL + pL            */
        mulsd   %xmm2, %xmm9            /* *(uL)              */
        movsd   %xmm9, 80(%rsp)         /* FL4 = (EL+pL)*uL   */

        /* ---------------------------------------------------------- */
        /* right state                                                 */
        /* ---------------------------------------------------------- */
        movsd   0(%r13), %xmm1          /* rhoR  */
        movsd   8(%r13), %xmm2          /* uR    */
        movsd   16(%r13), %xmm3         /* vR    */
        movsd   24(%r13), %xmm4         /* wR    */
        movsd   32(%r13), %xmm5         /* pR    */
        movsd   40(%r13), %xmm6         /* gammaR*/
        movsd   48(%r13), %xmm7         /* eR    */

        movsd   208(%rsp), %xmm0
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        ucomisd %xmm0, %xmm5
        jb      .Lzero

        movsd   %xmm6, %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm1, %xmm8
        sqrtsd  %xmm8, %xmm8
        movsd   %xmm8, 192(%rsp)

        movsd   %xmm2, %xmm9
        mulsd   %xmm9, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm4, %xmm10
        mulsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm1, %xmm9
        mulsd   .Lhalf(%rip), %xmm9
        addsd   %xmm7, %xmm9            /* ER */
        movsd   %xmm9, 144(%rsp)

        movsd   %xmm1, 104(%rsp)        /* rhoR */
        movsd   %xmm2, 112(%rsp)        /* uR   */
        movsd   %xmm3, 120(%rsp)        /* vR   */
        movsd   %xmm4, 128(%rsp)        /* wR   */
        movsd   %xmm5, 136(%rsp)        /* pR   */

        movsd   %xmm1, %xmm10
        mulsd   %xmm2, %xmm10           /* FR0 */
        movsd   %xmm10, 152(%rsp)
        movsd   %xmm2, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   %xmm5, %xmm11           /* FR1 */
        movsd   %xmm11, 160(%rsp)
        movsd   %xmm3, %xmm11
        mulsd   %xmm10, %xmm11          /* FR2 */
        movsd   %xmm11, 168(%rsp)
        movsd   %xmm4, %xmm11
        mulsd   %xmm10, %xmm11          /* FR3 */
        movsd   %xmm11, 176(%rsp)
        addsd   %xmm5, %xmm9            /* ER + pR */
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 184(%rsp)        /* FR4 */

        /* ---------------------------------------------------------- */
        /* Davis wave speeds                                            */
        /* ---------------------------------------------------------- */
        movsd   8(%rsp), %xmm0          /* uL */
        movsd   88(%rsp), %xmm1         /* cL */
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2            /* uL - cL */
        addsd   %xmm0, %xmm1            /* uL + cL */
        movsd   112(%rsp), %xmm3        /* uR */
        movsd   192(%rsp), %xmm4        /* cR */
        movsd   %xmm3, %xmm5
        subsd   %xmm4, %xmm5            /* uR - cR */
        addsd   %xmm3, %xmm4            /* uR + cR */
        minsd   %xmm5, %xmm2            /* SL = min */
        maxsd   %xmm4, %xmm1            /* SR = max */
        movsd   %xmm2, 96(%rsp)         /* SL */
        movsd   %xmm1, 200(%rsp)        /* SR */

        /* ---------------------------------------------------------- */
        /* choose solver                                               */
        /* ---------------------------------------------------------- */
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%r15)              /* shock of cell f-1 */
        jne     .Lhlle
        cmpq    $0, 8(%r15)             /* shock of cell f   */
        jne     .Lhlle

        /* ============================ HLLC ======================== */
.Lhllc:
        xorpd   %xmm0, %xmm0
        movsd   96(%rsp), %xmm1         /* SL */
        ucomisd %xmm0, %xmm1
        jnb     .Lleft_flux             /* SL >= 0 -> left flux */
        movsd   200(%rsp), %xmm2        /* SR */
        ucomisd %xmm0, %xmm2
        jb      .Lright_flux            /* SR <  0 -> right flux */

        /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
                / (rhoR*(SR-uR) - rhoL*(SL-uL))                    */
        movsd   200(%rsp), %xmm3
        subsd   112(%rsp), %xmm3        /* aR = SR - uR */
        movsd   96(%rsp), %xmm4
        subsd   8(%rsp), %xmm4          /* aL = SL - uL */
        movsd   104(%rsp), %xmm5
        mulsd   %xmm3, %xmm5            /* rhoR*aR */
        movsd   0(%rsp), %xmm6
        mulsd   %xmm4, %xmm6            /* rhoL*aL */
        movsd   %xmm5, %xmm7
        subsd   %xmm6, %xmm7            /* den */
        movsd   152(%rsp), %xmm8
        mulsd   %xmm3, %xmm8            /* rhoR*uR*aR */
        movsd   48(%rsp), %xmm9
        mulsd   %xmm4, %xmm9            /* rhoL*uL*aL */
        subsd   %xmm9, %xmm8
        addsd   32(%rsp), %xmm8         /* + pL */
        subsd   136(%rsp), %xmm8        /* - pR */
        divsd   %xmm7, %xmm8            /* qs */
        movsd   %xmm8, 216(%rsp)

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
        movsd   %xmm8, %xmm9
        subsd   8(%rsp), %xmm9          /* qs - uL */
        mulsd   %xmm6, %xmm9            /* * rhoL*aL */
        addsd   32(%rsp), %xmm9         /* + pL */
        movsd   %xmm9, 224(%rsp)

        /* pick the side */
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8
        jb      .Lhllc_right            /* qs < 0 -> right side */
        movq    %rsp, %rax
        movsd   96(%rsp), %xmm10        /* S = SL */
        jmp     .Lhllc_star
.Lhllc_right:
        leaq    104(%rsp), %rax
        movsd   200(%rsp), %xmm10       /* S = SR */
.Lhllc_star:
        /* rax -> side block:
             0 rho, 8 u, 16 v, 24 w, 32 p, 40 E,
            48 F0, 56 F1, 64 F2, 72 F3, 80 F4
           xmm10 = S                                                 */
        movsd   %xmm10, %xmm11
        subsd   8(%rax), %xmm11         /* S - u  */
        movsd   %xmm10, %xmm12
        subsd   216(%rsp), %xmm12       /* S - qs */
        movsd   %xmm11, %xmm13
        divsd   %xmm12, %xmm13          /* r = (S-u)/(S-qs) */
        movsd   %xmm13, %xmm1
        subsd   .Lone(%rip), %xmm1      /* r - 1 */

        /* x-momentum */
        movsd   0(%rax), %xmm2
        mulsd   %xmm13, %xmm2           /* rho*r */
        mulsd   216(%rsp), %xmm2        /* rho*r*qs */
        movsd   0(%rax), %xmm3
        mulsd   8(%rax), %xmm3          /* rho*u */
        subsd   %xmm3, %xmm2
        mulsd   %xmm10, %xmm2
        addsd   56(%rax), %xmm2
        movsd   %xmm2, 8(%r14)

        /* mass */
        movsd   0(%rax), %xmm2
        mulsd   %xmm1, %xmm2            /* rho*(r-1) */
        mulsd   %xmm10, %xmm2
        addsd   48(%rax), %xmm2
        movsd   %xmm2, 0(%r14)

        /* y-momentum */
        movsd   16(%rax), %xmm2
        mulsd   %xmm1, %xmm2            /* v*(r-1) */
        mulsd   0(%rax), %xmm2          /* rho*v*(r-1) */
        mulsd   %xmm10, %xmm2
        addsd   64(%rax), %xmm2
        movsd   %xmm2, 16(%r14)

        /* z-momentum */
        movsd   24(%rax), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   0(%rax), %xmm2
        mulsd   %xmm10, %xmm2
        addsd   72(%rax), %xmm2
        movsd   %xmm2, 24(%r14)

        /* energy */
        movsd   40(%rax), %xmm2
        mulsd   %xmm1, %xmm2            /* E*(r-1) */
        mulsd   %xmm10, %xmm2           /* S*E*(r-1) */
        addsd   80(%rax), %xmm2         /* + F4 */
        movsd   224(%rsp), %xmm3        /* ps */
        mulsd   216(%rsp), %xmm3        /* ps*qs */
        movsd   32(%rax), %xmm4         /* p */
        mulsd   8(%rax), %xmm4          /* p*u */
        subsd   %xmm4, %xmm3            /* ps*qs - p*u */
        mulsd   %xmm10, %xmm3           /* * S */
        divsd   %xmm12, %xmm3           /* / (S - qs) */
        addsd   %xmm3, %xmm2
        movsd   %xmm2, 32(%r14)
        jmp     .Lnext

        /* ============================ HLLE ======================== */
.Lhlle:
        movsd   200(%rsp), %xmm10       /* SR */
        movsd   96(%rsp), %xmm11        /* SL */
        movsd   %xmm10, %xmm12
        subsd   %xmm11, %xmm12          /* SR - SL (> 0) */
        movsd   %xmm10, %xmm13
        mulsd   %xmm11, %xmm13          /* SR*SL */

        /* mass */
        movsd   48(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   152(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   104(%rsp), %xmm2
        subsd   0(%rsp), %xmm2
        mulsd   %xmm13, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 0(%r14)

        /* x-momentum */
        movsd   56(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   160(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   152(%rsp), %xmm2        /* UR1 = rhoR*uR */
        subsd   48(%rsp), %xmm2         /* UL1 = rhoL*uL */
        mulsd   %xmm13, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 8(%r14)

        /* y-momentum */
        movsd   64(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   168(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   104(%rsp), %xmm2
        mulsd   120(%rsp), %xmm2        /* rhoR*vR */
        movsd   0(%rsp), %xmm3
        mulsd   16(%rsp), %xmm3         /* rhoL*vL */
        subsd   %xmm3, %xmm2
        mulsd   %xmm13, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 16(%r14)

        /* z-momentum */
        movsd   72(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   176(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   104(%rsp), %xmm2
        mulsd   128(%rsp), %xmm2        /* rhoR*wR */
        movsd   0(%rsp), %xmm3
        mulsd   24(%rsp), %xmm3         /* rhoL*wL */
        subsd   %xmm3, %xmm2
        mulsd   %xmm13, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 24(%r14)

        /* energy */
        movsd   80(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   184(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   144(%rsp), %xmm2        /* ER */
        subsd   40(%rsp), %xmm2         /* EL */
        mulsd   %xmm13, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

        /* ---------------- zero flux -------------------------------- */
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   %xmm0, 8(%r14)
        movsd   %xmm0, 16(%r14)
        movsd   %xmm0, 24(%r14)
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

        /* ---------------- left / right upwind fluxes ---------------- */
.Lleft_flux:
        movsd   48(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   80(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lnext

.Lright_flux:
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   168(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   184(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)

        /* ---------------- next face -------------------------------- */
.Lnext:
        addq    $56, %r12
        addq    $56, %r13
        addq    $40, %r14
        addq    $8, %r15
        decq    %r10
        jnz     .Lloop

        /* ---------------- epilogue --------------------------------- */
        addq    $0x110, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   spark_riemann, .-spark_riemann
        .section        .note.GNU-stack,"",@progbits
