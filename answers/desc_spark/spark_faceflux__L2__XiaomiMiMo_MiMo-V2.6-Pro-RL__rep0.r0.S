/* spark_faceflux(const long n, const double *q, const long *shock, long hybrid,
                  double tiny, double smalldens, double smallpres, double cvisc,
                  double *flux)

   x86-64, System V ABI, AT&T syntax, GNU assembler
   rdi = n , rsi = q , rdx = shock , rcx = hybrid , r8 = flux
   xmm0 = tiny , xmm1 = smalldens , xmm2 = smallpres , xmm3 = cvisc
*/
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $640, %rsp

        /* ---- frame -------------------------------------------------
           0x000 Q+ buffer A (old)   0x040 Q+ buffer B (cur)
           0x080 Q- buffer (right state)
           0x0C0 n   0x0C8 hybrid  0x0D0 tiny  0x0D8 smalldens
           0x0E0 smallpres  0x0E8 cvisc  0x0F0 (0.85-0.75)  0x0F8 f_C
           0x100 U_L (5)  0x128 U_R (5)  0x150 F_L (5)  0x178 F_R (5)
           0x1A0 U*_L(5)  0x1C8 U*_R(5)
           0x1F0 P1 0x1F8 P2 0x200 P3 0x208 M1 0x210 M2 0x218 M3
           0x220 t1 0x228 t2 0x230 t3
           0x240 S_L 0x248 S_R 0x250 q* 0x258 p* 0x260 nu
        ---------------------------------------------------------------- */
        movq    %rdi, 0xC0(%rsp)              /* n            */
        movq    %rsi, %r15                    /* q            */
        movq    %rdx, %r13                    /* shock        */
        movq    %rcx, 0xC8(%rsp)              /* hybrid       */
        movq    %r8,  %r14                    /* flux         */
        movsd   %xmm0, 0xD0(%rsp)             /* tiny         */
        movsd   %xmm1, 0xD8(%rsp)             /* smalldens    */
        movsd   %xmm2, 0xE0(%rsp)             /* smallpres    */
        movsd   %xmm3, 0xE8(%rsp)             /* cvisc        */

        movsd   .Lc85(%rip), %xmm0
        subsd   .Lc75(%rip), %xmm0
        movsd   %xmm0, 0xF0(%rsp)             /* 0.85-0.75    */
        movdqa  .Labsmask(%rip), %xmm15

        leaq    0x000(%rsp), %rbx             /* Q+ (old)     */
        leaq    0x040(%rsp), %rbp             /* Q+ (cur)     */
        movq    $-1, %r12                     /* C = -1       */

.LloopC:
        /* =========================================================
           1) flattening  f_C = min(f~(C-1), f~(C), f~(C+1))
           ========================================================= */
        movsd   .Lone(%rip), %xmm14           /* fmin = 1.0   */
        leaq    3(%r12), %rax                 /* j = C-1      */
        imulq   $56, %rax, %rax
        addq    %r15, %rax                    /* rax -> cell j*/
        movl    $3, %r10d

.Ljloop:
        movsd   -80(%rax), %xmm0              /* p(j-2)  */
        movsd   -24(%rax), %xmm1              /* p(j-1)  */
        movsd    32(%rax), %xmm2              /* p(j)    */
        movsd    88(%rax), %xmm3              /* p(j+1)  */
        movsd   144(%rax), %xmm4              /* p(j+2)  */
        movsd   -48(%rax), %xmm5              /* u(j-1)  */
        movsd    64(%rax), %xmm6              /* u(j+1)  */
        movsd    40(%rax), %xmm7              /* gamma(j)*/

        /* dp = |p(j+1) - p(j-1)| */
        movapd  %xmm3, %xmm8
        subsd   %xmm1, %xmm8
        andpd   %xmm15, %xmm8
        /* dd = |p(j+2) - p(j-2)| */
        movapd  %xmm4, %xmm9
        subsd   %xmm0, %xmm9
        andpd   %xmm15, %xmm9
        movsd   .Leta(%rip), %xmm10
        maxsd   %xmm10, %xmm9                 /* max(eta, dd) */
        /* b = dp / max(eta,dd) */
        movapd  %xmm8, %xmm11
        divsd   %xmm9, %xmm11
        /* Z = dp / (gamma*p) */
        mulsd   %xmm2, %xmm7
        movapd  %xmm8, %xmm12
        divsd   %xmm7, %xmm12
        /* a = max(0, min(1, (0.85-b)/(0.85-0.75))) */
        movsd   .Lc85(%rip), %xmm13
        subsd   %xmm11, %xmm13
        divsd   0xF0(%rsp), %xmm13
        movsd   .Lone(%rip), %xmm10
        minsd   %xmm10, %xmm13
        xorpd   %xmm10, %xmm10
        maxsd   %xmm10, %xmm13
        /* tmp = min(1, (0.75-Z)/(0.75-0.25)) */
        movsd   .Lc75(%rip), %xmm10
        subsd   %xmm12, %xmm10
        divsd   .Lc05(%rip), %xmm10
        movsd   .Lone(%rip), %xmm11
        minsd   %xmm11, %xmm10
        /* if u(j+1) < u(j-1): f~ = max(a, tmp)  else 1 */
        comisd  %xmm5, %xmm6
        jae     .Ljfixed
        maxsd   %xmm13, %xmm10
        movapd  %xmm10, %xmm13
        jmp     .Ljhave
.Ljfixed:
        movsd   .Lone(%rip), %xmm13
.Ljhave:
        minsd   %xmm13, %xmm14                /* fmin */
        addq    $56, %rax
        decl    %r10d
        jnz     .Ljloop
        movsd   %xmm14, 0xF8(%rsp)            /* f_C */

        /* =========================================================
           2) WENO5 reconstruction of cell C :  Q+ -> (rbp), Q- -> qm
           ========================================================= */
        leaq    4(%r12), %r10
        imulq   $56, %r10, %r10
        addq    %r15, %r10                    /* &q[7*(C+4)] */
        leaq    0x80(%rsp), %r8               /* Q- write ptr */
        movq    %rbp, %r9                     /* Q+ write ptr */
        movl    $7, %r11d

.Lvloop:
        movsd   -112(%r10), %xmm0             /* a = q(-2) */
        movsd   -56(%r10),  %xmm1             /* b = q(-1) */
        movsd    0(%r10),   %xmm2             /* c = q(0)  */
        movsd    56(%r10),  %xmm3             /* d = q(1)  */
        movsd    112(%r10), %xmm4             /* e = q(2)  */

        /* P1 = a/3 - 7b/6 + 11c/6 */
        movsd   .Lc1_3(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   .Lc7_6(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .Lc11_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 0x1F0(%rsp)

        /* P2 = -b/6 + 5c/6 + d/3 */
        movsd   .Lc1_6(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   .Lc5_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        movsd   .Lc1_3(%rip), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 0x1F8(%rsp)

        /* P3 = c/3 + 5d/6 - e/6 */
        movsd   .Lc1_3(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .Lc5_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   .Lc1_6(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm5, 0x200(%rsp)

        /* M1 = -a/6 + 5b/6 + c/3 */
        movsd   .Lc1_6(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   .Lc5_6(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        movsd   .Lc1_3(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 0x208(%rsp)

        /* M2 = b/3 + 5c/6 - d/6 */
        movsd   .Lc1_3(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   .Lc5_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   .Lc1_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm5, 0x210(%rsp)

        /* M3 = 11c/6 - 7d/6 + e/3 */
        movsd   .Lc11_6(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .Lc7_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .Lc1_3(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 0x218(%rsp)

        /* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                  /* u1 */
        movsd   .Lfour(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   .Lthree(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        movapd  %xmm0, %xmm9
        addsd   %xmm8, %xmm9
        subsd   %xmm7, %xmm9                  /* v1 */
        movapd  %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc13_12(%rip), %xmm7
        movapd  %xmm9, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .Lc025(%rip), %xmm10
        addsd   %xmm10, %xmm7
        movsd   %xmm7, 0x220(%rsp)

        /* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6                  /* u2 */
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7                  /* v2 */
        movapd  %xmm6, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc13_12(%rip), %xmm8
        movapd  %xmm7, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lc025(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, 0x228(%rsp)

        /* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6                  /* u3 */
        movsd   .Lthree(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .Lfour(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        movapd  %xmm7, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9                  /* v3 */
        movapd  %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc13_12(%rip), %xmm7
        movapd  %xmm9, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .Lc025(%rip), %xmm10
        addsd   %xmm10, %xmm7
        movsd   %xmm7, 0x230(%rsp)

        /* tau5 = |beta1 - beta3| ;  t_k = 1 + tau5/(beta_k + 1e-36) */
        movsd   0x220(%rsp), %xmm5
        subsd   0x230(%rsp), %xmm5
        andpd   %xmm15, %xmm5                 /* tau5 */

        movsd   0x220(%rsp), %xmm6
        addsd   .Lc1e36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        movsd   .Lone(%rip), %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 0x220(%rsp)            /* t1 */

        movsd   0x228(%rsp), %xmm6
        addsd   .Lc1e36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        movsd   .Lone(%rip), %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 0x228(%rsp)            /* t2 */

        movsd   0x230(%rsp), %xmm6
        addsd   .Lc1e36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        movsd   .Lone(%rip), %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 0x230(%rsp)            /* t3 */

        /* -------- plus stencil -------- */
        movsd   .Lc01(%rip), %xmm6
        mulsd   0x220(%rsp), %xmm6            /* w1 = 0.1 t1 */
        movsd   .Lc06(%rip), %xmm7
        mulsd   0x228(%rsp), %xmm7            /* w2 = 0.6 t2 */
        movsd   .Lc03(%rip), %xmm8
        mulsd   0x230(%rsp), %xmm8            /* w3 = 0.3 t3 */
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9                  /* sum+ */
        movapd  %xmm6, %xmm10
        mulsd   0x1F0(%rsp), %xmm10
        movapd  %xmm7, %xmm11
        mulsd   0x1F8(%rsp), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm8, %xmm11
        mulsd   0x200(%rsp), %xmm11
        addsd   %xmm11, %xmm10
        divsd   %xmm9, %xmm10                 /* valP */

        /* -------- minus stencil -------- */
        movsd   .Lc03(%rip), %xmm6
        mulsd   0x220(%rsp), %xmm6
        movsd   .Lc06(%rip), %xmm7
        mulsd   0x228(%rsp), %xmm7
        movsd   .Lc01(%rip), %xmm8
        mulsd   0x230(%rsp), %xmm8
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9                  /* sum- */
        movapd  %xmm6, %xmm11
        mulsd   0x208(%rsp), %xmm11
        movapd  %xmm7, %xmm12
        mulsd   0x210(%rsp), %xmm12
        addsd   %xmm12, %xmm11
        movapd  %xmm8, %xmm12
        mulsd   0x218(%rsp), %xmm12
        addsd   %xmm12, %xmm11
        divsd   %xmm9, %xmm11                 /* valM */

        /* q+ = f*valP + (1-f)*c ;  q- = f*valM + (1-f)*c */
        movsd   .Lone(%rip), %xmm13
        subsd   %xmm14, %xmm13                /* 1-f */
        mulsd   %xmm2, %xmm13                 /* (1-f)*c */
        movapd  %xmm14, %xmm12
        mulsd   %xmm10, %xmm12                /* f*valP */
        addsd   %xmm13, %xmm12                /* q+ */
        movapd  %xmm14, %xmm10
        mulsd   %xmm11, %xmm10                /* f*valM */
        addsd   %xmm13, %xmm10                /* q- */

        /* if (q+ - c)(c - q-) <= 0 then both = c */
        movapd  %xmm12, %xmm13
        subsd   %xmm2, %xmm13                 /* q+ - c */
        movapd  %xmm2, %xmm11
        subsd   %xmm10, %xmm11                /* c - q- */
        mulsd   %xmm11, %xmm13
        xorpd   %xmm11, %xmm11
        comisd  %xmm11, %xmm13
        jbe     .Lreset
        movsd   %xmm12, (%r9)
        movsd   %xmm10, (%r8)
        jmp     .Lvarcont
.Lreset:
        movsd   %xmm2, (%r9)
        movsd   %xmm2, (%r8)
.Lvarcont:
        addq    $8, %r10
        addq    $8, %r8
        addq    $8, %r9
        decl    %r11d
        jnz     .Lvloop

        /* =========================================================
           3) face f = C face states + Riemann + artificial viscosity
           ========================================================= */
        testq   %r12, %r12
        js      .Lskipflux

        /* floor the reconstructed states */
        movsd   0xD8(%rsp), %xmm0
        maxsd   (%rbx), %xmm0
        movsd   %xmm0, (%rbx)                 /* rhoL */
        movsd   0xE0(%rsp), %xmm0
        maxsd   32(%rbx), %xmm0
        movsd   %xmm0, 32(%rbx)               /* pL   */
        movsd   0xD8(%rsp), %xmm0
        maxsd   0x80(%rsp), %xmm0
        movsd   %xmm0, 0x80(%rsp)             /* rhoR */
        movsd   0xE0(%rsp), %xmm0
        maxsd   0xA0(%rsp), %xmm0
        movsd   %xmm0, 0xA0(%rsp)             /* pR   */

        /* degenerate state check */
        movsd   0xD0(%rsp), %xmm0             /* tiny */
        movsd   (%rbx), %xmm1
        comisd  %xmm0, %xmm1
        jb      .LzeroFlux
        movsd   32(%rbx), %xmm1
        comisd  %xmm0, %xmm1
        jb      .LzeroFlux
        movsd   0x80(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .LzeroFlux
        movsd   0xA0(%rsp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .LzeroFlux

        /* sound speeds */
        movsd   40(%rbx), %xmm0
        mulsd   32(%rbx), %xmm0
        divsd   (%rbx), %xmm0
        sqrtsd  %xmm0, %xmm0                  /* cL */
        movsd   0xA8(%rsp), %xmm1
        mulsd   0xA0(%rsp), %xmm1
        divsd   0x80(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1                  /* cR */

        /* S_L , S_R */
        movsd   8(%rbx), %xmm2
        subsd   %xmm0, %xmm2
        movsd   0x88(%rsp), %xmm3
        subsd   %xmm1, %xmm3
        movapd  %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movapd  %xmm2, %xmm5
        maxsd   %xmm3, %xmm5
        movsd   %xmm4, 0x240(%rsp)            /* S_L */
        movsd   %xmm5, 0x248(%rsp)            /* S_R */

        /* U_L and F_L */
        movsd   8(%rbx), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rbx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rbx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rbx), %xmm0
        mulsd   .Lc05(%rip), %xmm0
        addsd   48(%rbx), %xmm0
        movsd   %xmm0, 0x120(%rsp)            /* E_L */
        movsd   (%rbx), %xmm1
        movsd   %xmm1, 0x100(%rsp)            /* U_L[0] */
        movsd   8(%rbx), %xmm1
        mulsd   (%rbx), %xmm1
        movsd   %xmm1, 0x108(%rsp)            /* U_L[1] */
        movsd   16(%rbx), %xmm1
        mulsd   (%rbx), %xmm1
        movsd   %xmm1, 0x110(%rsp)            /* U_L[2] */
        movsd   24(%rbx), %xmm1
        mulsd   (%rbx), %xmm1
        movsd   %xmm1, 0x118(%rsp)            /* U_L[3] */

        movsd   0x108(%rsp), %xmm1
        movsd   %xmm1, 0x150(%rsp)            /* F_L[0] */
        movsd   0x108(%rsp), %xmm1
        mulsd   8(%rbx), %xmm1
        addsd   32(%rbx), %xmm1
        movsd   %xmm1, 0x158(%rsp)            /* F_L[1] */
        movsd   0x108(%rsp), %xmm1
        mulsd   16(%rbx), %xmm1
        movsd   %xmm1, 0x160(%rsp)            /* F_L[2] */
        movsd   0x108(%rsp), %xmm1
        mulsd   24(%rbx), %xmm1
        movsd   %xmm1, 0x168(%rsp)            /* F_L[3] */
        movsd   0x120(%rsp), %xmm1
        addsd   32(%rbx), %xmm1
        mulsd   8(%rbx), %xmm1
        movsd   %xmm1, 0x170(%rsp)            /* F_L[4] */

        /* U_R and F_R */
        movsd   0x88(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   0x90(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0x98(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0x80(%rsp), %xmm0
        mulsd   .Lc05(%rip), %xmm0
        addsd   0xB0(%rsp), %xmm0
        movsd   %xmm0, 0x148(%rsp)            /* E_R */
        movsd   0x80(%rsp), %xmm1
        movsd   %xmm1, 0x128(%rsp)            /* U_R[0] */
        movsd   0x88(%rsp), %xmm1
        mulsd   0x80(%rsp), %xmm1
        movsd   %xmm1, 0x130(%rsp)            /* U_R[1] */
        movsd   0x90(%rsp), %xmm1
        mulsd   0x80(%rsp), %xmm1
        movsd   %xmm1, 0x138(%rsp)            /* U_R[2] */
        movsd   0x98(%rsp), %xmm1
        mulsd   0x80(%rsp), %xmm1
        movsd   %xmm1, 0x140(%rsp)            /* U_R[3] */

        movsd   0x130(%rsp), %xmm1
        movsd   %xmm1, 0x178(%rsp)            /* F_R[0] */
        movsd   0x130(%rsp), %xmm1
        mulsd   0x88(%rsp), %xmm1
        addsd   0xA0(%rsp), %xmm1
        movsd   %xmm1, 0x180(%rsp)            /* F_R[1] */
        movsd   0x130(%rsp), %xmm1
        mulsd   0x90(%rsp), %xmm1
        movsd   %xmm1, 0x188(%rsp)            /* F_R[2] */
        movsd   0x130(%rsp), %xmm1
        mulsd   0x98(%rsp), %xmm1
        movsd   %xmm1, 0x190(%rsp)            /* F_R[3] */
        movsd   0x148(%rsp), %xmm1
        addsd   0xA0(%rsp), %xmm1
        mulsd   0x88(%rsp), %xmm1
        movsd   %xmm1, 0x198(%rsp)            /* F_R[4] */

        /* hybrid && H ? */
        cmpq    $0, 0xC8(%rsp)
        je      .Lriemann
        movq    (%r13, %r12, 8), %rax
        orq     8(%r13, %r12, 8), %rax
        je      .Lriemann

        /* ---------------- HLL ---------------- */
        movsd   0x240(%rsp), %xmm0            /* S_L */
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .LHLLleft
        movsd   0x248(%rsp), %xmm2            /* S_R */
        comisd  %xmm1, %xmm2
        jb      .LHLLright
        movapd  %xmm2, %xmm3                  /* S_R - S_L */
        subsd   %xmm0, %xmm3
        movapd  %xmm2, %xmm4                  /* S_R*S_L   */
        mulsd   %xmm0, %xmm4

        movsd   0x150(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   0x178(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   0x128(%rsp), %xmm6
        subsd   0x100(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 0(%r14)

        movsd   0x158(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   0x180(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   0x130(%rsp), %xmm6
        subsd   0x108(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 8(%r14)

        movsd   0x160(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   0x188(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   0x138(%rsp), %xmm6
        subsd   0x110(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 16(%r14)

        movsd   0x168(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   0x190(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   0x140(%rsp), %xmm6
        subsd   0x118(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 24(%r14)

        movsd   0x170(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   0x198(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        subsd   %xmm6, %xmm5
        movsd   0x148(%rsp), %xmm6
        subsd   0x120(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, 32(%r14)
        jmp     .Lvisc

.LHLLleft:
        movsd   0x150(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x158(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x160(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x168(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x170(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

.LHLLright:
        movsd   0x178(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x180(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x188(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x190(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x198(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

        /* ---------------- two-shock Riemann ---------------- */
.Lriemann:
        movsd   0x240(%rsp), %xmm0
        subsd   8(%rbx), %xmm0                /* N_L */
        movsd   0x248(%rsp), %xmm1
        subsd   0x88(%rsp), %xmm1             /* N_R */
        movapd  %xmm0, %xmm2
        mulsd   (%rbx), %xmm2                 /* rhoL*N_L */
        movapd  %xmm1, %xmm3
        mulsd   0x80(%rsp), %xmm3             /* rhoR*N_R */

        /* q* */
        movapd  %xmm3, %xmm4
        subsd   %xmm2, %xmm4                  /* denominator */
        movapd  %xmm3, %xmm5
        mulsd   0x88(%rsp), %xmm5
        movapd  %xmm2, %xmm6
        mulsd   8(%rbx), %xmm6
        subsd   %xmm6, %xmm5
        addsd   32(%rbx), %xmm5
        subsd   0xA0(%rsp), %xmm5
        divsd   %xmm4, %xmm5                  /* q* */
        movsd   %xmm5, 0x250(%rsp)

        /* p* */
        movapd  %xmm5, %xmm6
        subsd   8(%rbx), %xmm6                /* q* - u_L */
        mulsd   %xmm2, %xmm6
        addsd   32(%rbx), %xmm6               /* p* */
        movsd   %xmm6, 0x258(%rsp)

        /* U*_L */
        movsd   0x240(%rsp), %xmm7
        subsd   %xmm5, %xmm7                  /* D_L */
        movapd  %xmm2, %xmm8
        divsd   %xmm7, %xmm8
        movsd   %xmm8, 0x1A0(%rsp)            /* rho*_L */
        movapd  %xmm8, %xmm9
        mulsd   %xmm5, %xmm9
        movsd   %xmm9, 0x1A8(%rsp)            /* rho*_L q* */
        movapd  %xmm2, %xmm9
        mulsd   16(%rbx), %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1B0(%rsp)
        movapd  %xmm2, %xmm9
        mulsd   24(%rbx), %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1B8(%rsp)
        movsd   0x120(%rsp), %xmm9
        mulsd   %xmm0, %xmm9
        movapd  %xmm6, %xmm10
        mulsd   %xmm5, %xmm10
        addsd   %xmm10, %xmm9
        movsd   32(%rbx), %xmm10
        mulsd   8(%rbx), %xmm10
        subsd   %xmm10, %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1C0(%rsp)

        /* U*_R */
        movsd   0x248(%rsp), %xmm7
        subsd   %xmm5, %xmm7                  /* D_R */
        movapd  %xmm3, %xmm8
        divsd   %xmm7, %xmm8
        movsd   %xmm8, 0x1C8(%rsp)            /* rho*_R */
        movapd  %xmm8, %xmm9
        mulsd   %xmm5, %xmm9
        movsd   %xmm9, 0x1D0(%rsp)
        movapd  %xmm3, %xmm9
        mulsd   0x90(%rsp), %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1D8(%rsp)
        movapd  %xmm3, %xmm9
        mulsd   0x98(%rsp), %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1E0(%rsp)
        movsd   0x148(%rsp), %xmm9
        mulsd   %xmm1, %xmm9
        movapd  %xmm6, %xmm10
        mulsd   %xmm5, %xmm10
        addsd   %xmm10, %xmm9
        movsd   0xA0(%rsp), %xmm10
        mulsd   0x88(%rsp), %xmm10
        subsd   %xmm10, %xmm9
        divsd   %xmm7, %xmm9
        movsd   %xmm9, 0x1E8(%rsp)

        /* branch selection */
        xorpd   %xmm11, %xmm11
        movsd   0x240(%rsp), %xmm12           /* S_L */
        comisd  %xmm11, %xmm12
        jae     .LcaseFL
        movsd   0x250(%rsp), %xmm13           /* q* */
        comisd  %xmm11, %xmm13
        jae     .LcaseB2
        movsd   0x248(%rsp), %xmm11           /* S_R */
        comisd  %xmm11, %xmm2                 /* dummy-compare free path */
        /* compare S_R >= 0 */
        movsd   0x248(%rsp), %xmm11
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm11
        jae     .LcaseC2
        jmp     .LcaseFR

.LcaseFL:
        movsd   0x150(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x158(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x160(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x168(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x170(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

.LcaseFR:
        movsd   0x178(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x180(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x188(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x190(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x198(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

        /* F = F_L + S_L (U*_L - U_L) */
.LcaseB2:
        movsd   0x240(%rsp), %xmm7
        movsd   0x1A0(%rsp), %xmm0
        subsd   0x100(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x150(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x1A8(%rsp), %xmm0
        subsd   0x108(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x158(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x1B0(%rsp), %xmm0
        subsd   0x110(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x160(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x1B8(%rsp), %xmm0
        subsd   0x118(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x168(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x1C0(%rsp), %xmm0
        subsd   0x120(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x170(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

        /* F = F_R + S_R (U*_R - U_R) */
.LcaseC2:
        movsd   0x248(%rsp), %xmm7
        movsd   0x1C8(%rsp), %xmm0
        subsd   0x128(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x178(%rsp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   0x1D0(%rsp), %xmm0
        subsd   0x130(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x180(%rsp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   0x1D8(%rsp), %xmm0
        subsd   0x138(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x188(%rsp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   0x1E0(%rsp), %xmm0
        subsd   0x140(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x190(%rsp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   0x1E8(%rsp), %xmm0
        subsd   0x148(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   0x198(%rsp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lvisc

        /* ------------ degenerate: zero Riemann flux ------------ */
.LzeroFlux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   %xmm0, 8(%r14)
        movsd   %xmm0, 16(%r14)
        movsd   %xmm0, 24(%r14)
        movsd   %xmm0, 32(%r14)

        /* ------------ artificial viscosity ------------ */
.Lvisc:
        leaq    4(%r12), %r10
        imulq   $56, %r10, %r10
        addq    %r15, %r10                    /* cell B = C ; cell A = C-1 */

        movsd   -48(%r10), %xmm0              /* u_A */
        subsd   8(%r10), %xmm0                /* u_A - u_B */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   0xE8(%rsp), %xmm0             /* cvisc */
        movsd   %xmm0, 0x260(%rsp)            /* nu */

        /* W_A -> 0x100 */
        movsd   -56(%r10), %xmm0              /* rhoA */
        movsd   %xmm0, 0x100(%rsp)
        movsd   -48(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x108(%rsp)
        movsd   -40(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x110(%rsp)
        movsd   -32(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x118(%rsp)
        movsd   -48(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   .Lc05(%rip), %xmm1
        addsd   -8(%r10), %xmm1               /* + epsA */
        movsd   %xmm1, 0x120(%rsp)

        /* W_B -> 0x128 */
        movsd   (%r10), %xmm0                 /* rhoB */
        movsd   %xmm0, 0x128(%rsp)
        movsd   8(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x130(%rsp)
        movsd   16(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x138(%rsp)
        movsd   24(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 0x140(%rsp)
        movsd   8(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   .Lc05(%rip), %xmm1
        addsd   48(%r10), %xmm1               /* + epsB */
        movsd   %xmm1, 0x148(%rsp)

        /* flux += nu (W_A - W_B) */
        movsd   0x260(%rsp), %xmm8

        movsd   0x100(%rsp), %xmm0
        subsd   0x128(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   0(%r14), %xmm0
        movsd   %xmm0, 0(%r14)

        movsd   0x108(%rsp), %xmm0
        subsd   0x130(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   8(%r14), %xmm0
        movsd   %xmm0, 8(%r14)

        movsd   0x110(%rsp), %xmm0
        subsd   0x138(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   16(%r14), %xmm0
        movsd   %xmm0, 16(%r14)

        movsd   0x118(%rsp), %xmm0
        subsd   0x140(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   24(%r14), %xmm0
        movsd   %xmm0, 24(%r14)

        movsd   0x120(%rsp), %xmm0
        subsd   0x148(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   32(%r14), %xmm0
        movsd   %xmm0, 32(%r14)

        addq    $40, %r14                     /* next face */

.Lskipflux:
        xchg    %rbx, %rbp
        incq    %r12
        cmpq    0xC0(%rsp), %r12
        jle     .LloopC

        addq    $640, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align 16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
.Lone:          .double 1.0
.Lc05:          .double 0.5
.Lc025:         .double 0.25
.Lc01:          .double 0.1
.Lc03:          .double 0.3
.Lc06:          .double 0.6
.Lc75:          .double 0.75
.Lc85:          .double 0.85
.Leta:          .double 1e-99
.Lc1e36:        .double 1e-36
.Lc1_3:         .double 0.3333333333333333
.Lc1_6:         .double 0.16666666666666666
.Lc5_6:         .double 0.8333333333333334
.Lc7_6:         .double 1.1666666666666667
.Lc11_6:        .double 1.8333333333333333
.Lc13_12:       .double 1.0833333333333333
.Ltwo:          .double 2.0
.Lthree:        .double 3.0
.Lfour:         .double 4.0
