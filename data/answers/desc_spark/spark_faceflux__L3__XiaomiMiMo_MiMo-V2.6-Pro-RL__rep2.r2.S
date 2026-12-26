        .text
        .p2align 4
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $472, %rsp

        /* ---- save the remaining arguments ---- */
        movq    %rcx, 0x168(%rsp)               /* hybrid        */
        movsd   %xmm0, 0x170(%rsp)              /* tiny          */
        movsd   %xmm1, 0x178(%rsp)              /* smalldens     */
        movsd   %xmm2, 0x180(%rsp)              /* smallpres     */
        movsd   %xmm3, 0x188(%rsp)              /* cvisc         */

        movq    %rdi, %r15                      /* n             */
        xorl    %r14d, %r14d                    /* f = 0         */
        leaq    224(%rsi), %r12                 /* &q[cell f]    */
        movq    %rdx, %r13                      /* &shock[f]     */
        movq    %r8, %rbp                       /* &flux[5*f]    */

        /*=================================================================*
         * loop over faces f = 0 .. n                                       *
         *=================================================================*/
.Lface:

        /*---------------------------------------------------------------
         * 1.  flattening coefficients for cells f-1 and f
         *--------------------------------------------------------------*/
        leaq    0x00(%rsp), %rbx                /* &coef[0]            */
        leaq    -56(%r12), %rcx                 /* &cell c (c = f-1)   */
        movl    $2, %r10d
.Lflatcell:
        movsd   .Lk1(%rip), %xmm0
        movsd   %xmm0, (%rbx)                   /* coeff = 1           */
        leaq    -56(%rcx), %r8                  /* &cell j (c-1)       */
        movl    $3, %r11d
.Lflatj:
        /* d = |p[j+1]-p[j-1]|  */
        movsd   88(%r8), %xmm0
        subsd   -24(%r8), %xmm0
        andpd   .Labsd(%rip), %xmm0
        /* |p[j+2]-p[j-2]|  */
        movsd   144(%r8), %xmm1
        subsd   -80(%r8), %xmm1
        andpd   .Labsd(%rip), %xmm1
        movsd   .Lker99(%rip), %xmm2
        maxsd   %xmm1, %xmm2                    /* max(den,1e-99)      */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3                    /* beta = d/den        */
        movsd   40(%r8), %xmm4                  /* gamma[j]            */
        mulsd   32(%r8), %xmm4                  /* * p[j]              */
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5                    /* z = d/(gamma p)     */
        movsd   64(%r8), %xmm6                  /* u[j+1]              */
        movsd   -48(%r8), %xmm7                 /* u[j-1]              */
        comisd  %xmm7, %xmm6                    /* u[j+1] ? u[j-1]     */
        jae     .Lflatone
        movsd   .Lk085(%rip), %xmm0
        subsd   %xmm3, %xmm0                    /* 0.85 - beta         */
        divsd   .Lk01(%rip), %xmm0              /* / (0.85-0.75)       */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0                    /* clamp to 0          */
        movsd   .Lk1(%rip), %xmm1
        minsd   %xmm1, %xmm0                    /* clamp to 1          */
        movsd   .Lk075(%rip), %xmm2
        subsd   %xmm5, %xmm2                    /* 0.75 - z            */
        divsd   .Lk05(%rip), %xmm2              /* / (0.75-0.25)       */
        minsd   %xmm1, %xmm2                    /* cap at 1            */
        maxsd   %xmm2, %xmm0                    /* value for j         */
        jmp     .Lflatmin
.Lflatone:
        movsd   .Lk1(%rip), %xmm0
.Lflatmin:
        movsd   (%rbx), %xmm1
        minsd   %xmm0, %xmm1
        movsd   %xmm1, (%rbx)                   /* min of the three    */
        addq    $56, %r8
        decl    %r11d
        jnz     .Lflatj
        addq    $8, %rbx
        addq    $56, %rcx
        decl    %r10d
        jnz     .Lflatcell

        /*---------------------------------------------------------------
         * 2.  reconstruction of the two face states
         *     stateL = right face value of cell f-1
         *     stateR = left  face value of cell f
         *--------------------------------------------------------------*/
        xorl    %r10d, %r10d                    /* 0 -> f-1 , 1 -> f   */
.Lrecell:
        leaq    -56(%r12), %rcx                 /* &cell c             */
        leaq    0x10(%rsp), %r9                 /* destination state   */
        testl   %r10d, %r10d
        jz      .Lrecinit
        addq    $56, %rcx
        leaq    0x48(%rsp), %r9
.Lrecinit:
        xorl    %eax, %eax                      /* variable v          */
.Lrecvar:
        leaq    (%rcx,%rax,8), %r11             /* &s2                 */
        movsd   (%r11), %xmm0                   /* s2                  */
        movsd   -56(%r11), %xmm1                /* s1                  */
        movsd   56(%r11), %xmm2                 /* s3                  */
        movsd   -112(%r11), %xmm3               /* s0                  */
        movsd   112(%r11), %xmm4                /* s4                  */

        /* ---- b1 ---- */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5                    /* 2 s1                */
        movapd  %xmm3, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm0, %xmm6                    /* s0-2s1+s2           */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm5                    /* 4 s1                */
        movapd  %xmm3, %xmm7
        subsd   %xmm5, %xmm7                    /* s0-4s1              */
        movapd  %xmm0, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm0, %xmm5                    /* 3 s2                */
        addsd   %xmm5, %xmm7                    /* s0-4s1+3s2          */
        mulsd   %xmm6, %xmm6
        mulsd   .Lk1312(%rip), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .Lk025(%rip), %xmm7
        addsd   %xmm7, %xmm6                    /* b1                  */

        /* ---- b2 ---- */
        movapd  %xmm1, %xmm5
        movapd  %xmm0, %xmm7
        addsd   %xmm7, %xmm7                    /* 2 s2                */
        subsd   %xmm7, %xmm5                    /* s1-2s2              */
        addsd   %xmm2, %xmm5                    /* s1-2s2+s3           */
        movapd  %xmm1, %xmm8
        subsd   %xmm2, %xmm8                    /* s1-s3               */
        mulsd   %xmm5, %xmm5
        mulsd   .Lk1312(%rip), %xmm5
        mulsd   %xmm8, %xmm8
        mulsd   .Lk025(%rip), %xmm8
        addsd   %xmm8, %xmm5                    /* b2                  */

        /* ---- b3 ---- */
        movapd  %xmm2, %xmm9
        addsd   %xmm9, %xmm9                    /* 2 s3                */
        movapd  %xmm0, %xmm8
        subsd   %xmm9, %xmm8                    /* s2-2s3              */
        addsd   %xmm4, %xmm8                    /* s2-2s3+s4           */
        movapd  %xmm0, %xmm9
        addsd   %xmm0, %xmm9
        addsd   %xmm0, %xmm9                    /* 3 s2                */
        movapd  %xmm2, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10                  /* 4 s3                */
        subsd   %xmm10, %xmm9
        addsd   %xmm4, %xmm9                    /* 3s2-4s3+s4          */
        mulsd   %xmm8, %xmm8
        mulsd   .Lk1312(%rip), %xmm8
        mulsd   %xmm9, %xmm9
        mulsd   .Lk025(%rip), %xmm9
        addsd   %xmm9, %xmm8                    /* b3                  */

        /* ---- tau, c1, c2, c3 ---- */
        movapd  %xmm6, %xmm9
        subsd   %xmm8, %xmm9
        andpd   .Labsd(%rip), %xmm9             /* tau = |b1-b3|       */
        movsd   .Lker(%rip), %xmm10
        movapd  %xmm10, %xmm11
        addsd   %xmm6, %xmm11
        movapd  %xmm9, %xmm12
        divsd   %xmm11, %xmm12
        addsd   .Lk1(%rip), %xmm12
        movsd   %xmm12, 0x190(%rsp)             /* c1                  */
        movapd  %xmm10, %xmm11
        addsd   %xmm5, %xmm11
        movapd  %xmm9, %xmm12
        divsd   %xmm11, %xmm12
        addsd   .Lk1(%rip), %xmm12
        movsd   %xmm12, 0x198(%rsp)             /* c2                  */
        addsd   %xmm8, %xmm10
        divsd   %xmm10, %xmm9
        addsd   .Lk1(%rip), %xmm9
        movsd   %xmm9, 0x1a0(%rsp)              /* c3                  */

        /* ---- right face candidate ---- */
        movapd  %xmm3, %xmm12
        addsd   %xmm3, %xmm12                   /* 2 s0                */
        movapd  %xmm1, %xmm13
        mulsd   .Lk7(%rip), %xmm13              /* 7 s1                */
        subsd   %xmm13, %xmm12
        movapd  %xmm0, %xmm13
        mulsd   .Lk11(%rip), %xmm13             /* 11 s2               */
        addsd   %xmm13, %xmm12
        divsd   .Lk6(%rip), %xmm12              /* P1R                 */
        movapd  %xmm0, %xmm13
        mulsd   .Lk5(%rip), %xmm13              /* 5 s2                */
        subsd   %xmm1, %xmm13                   /* -s1+5s2             */
        movapd  %xmm2, %xmm14
        addsd   %xmm2, %xmm14                   /* 2 s3                */
        addsd   %xmm14, %xmm13
        divsd   .Lk6(%rip), %xmm13              /* P2R                 */
        movapd  %xmm0, %xmm14
        addsd   %xmm0, %xmm14                   /* 2 s2                */
        movapd  %xmm2, %xmm15
        mulsd   .Lk5(%rip), %xmm15              /* 5 s3                */
        addsd   %xmm15, %xmm14
        subsd   %xmm4, %xmm14
        divsd   .Lk6(%rip), %xmm14              /* P3R                 */
        movsd   .Lk01(%rip), %xmm5
        mulsd   0x190(%rsp), %xmm5              /* 0.1 c1              */
        movsd   .Lk06(%rip), %xmm6
        mulsd   0x198(%rsp), %xmm6              /* 0.6 c2              */
        movsd   .Lk03(%rip), %xmm7
        mulsd   0x1a0(%rsp), %xmm7              /* 0.3 c3              */
        movapd  %xmm5, %xmm8
        mulsd   %xmm12, %xmm5
        movapd  %xmm6, %xmm9
        mulsd   %xmm13, %xmm6
        movapd  %xmm7, %xmm10
        mulsd   %xmm14, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5                    /* numerator           */
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8                   /* denominator         */
        divsd   %xmm8, %xmm5                    /* R                   */
        movsd   %xmm5, 0x1a8(%rsp)

        /* ---- left face candidate ---- */
        movapd  %xmm1, %xmm12
        mulsd   .Lk5(%rip), %xmm12              /* 5 s1                */
        subsd   %xmm3, %xmm12                   /* -s0+5s1             */
        movapd  %xmm0, %xmm13
        addsd   %xmm0, %xmm13                   /* 2 s2                */
        addsd   %xmm13, %xmm12
        divsd   .Lk6(%rip), %xmm12              /* P1L                 */
        movapd  %xmm1, %xmm13
        addsd   %xmm1, %xmm13                   /* 2 s1                */
        movapd  %xmm0, %xmm14
        mulsd   .Lk5(%rip), %xmm14              /* 5 s2                */
        addsd   %xmm14, %xmm13
        subsd   %xmm2, %xmm13
        divsd   .Lk6(%rip), %xmm13              /* P2L                 */
        movapd  %xmm0, %xmm14
        mulsd   .Lk11(%rip), %xmm14             /* 11 s2               */
        movapd  %xmm2, %xmm15
        mulsd   .Lk7(%rip), %xmm15              /* 7 s3                */
        subsd   %xmm15, %xmm14
        movapd  %xmm4, %xmm15
        addsd   %xmm4, %xmm15                   /* 2 s4                */
        addsd   %xmm15, %xmm14
        divsd   .Lk6(%rip), %xmm14              /* P3L                 */
        movsd   .Lk03(%rip), %xmm5
        mulsd   0x190(%rsp), %xmm5              /* 0.3 c1              */
        movsd   .Lk06(%rip), %xmm6
        mulsd   0x198(%rsp), %xmm6              /* 0.6 c2              */
        movsd   .Lk01(%rip), %xmm7
        mulsd   0x1a0(%rsp), %xmm7              /* 0.1 c3              */
        movapd  %xmm5, %xmm8
        mulsd   %xmm12, %xmm5
        movapd  %xmm6, %xmm9
        mulsd   %xmm13, %xmm6
        movapd  %xmm7, %xmm10
        mulsd   %xmm14, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        divsd   %xmm8, %xmm5                    /* L                   */
        movsd   %xmm5, 0x1b0(%rsp)

        /* ---- mixing with the cell value ---- */
        movsd   0x00(%rsp,%r10,8), %xmm6        /* coefficient         */
        movsd   .Lk1(%rip), %xmm7
        subsd   %xmm6, %xmm7                    /* 1 - coef            */
        movapd  %xmm7, %xmm9
        mulsd   %xmm0, %xmm9                    /* (1-coef) s2         */
        movsd   0x1a8(%rsp), %xmm8              /* R                   */
        mulsd   %xmm6, %xmm8
        addsd   %xmm9, %xmm8                    /* right               */
        movsd   0x1b0(%rsp), %xmm10             /* L                   */
        mulsd   %xmm6, %xmm10
        addsd   %xmm9, %xmm10                   /* left                */

        /* ---- extremum clipping ---- */
        movapd  %xmm8, %xmm11
        subsd   %xmm0, %xmm11                   /* right - s2          */
        movapd  %xmm0, %xmm12
        subsd   %xmm10, %xmm12                  /* s2 - left           */
        mulsd   %xmm12, %xmm11
        xorpd   %xmm13, %xmm13
        comisd  %xmm13, %xmm11
        jbe     .Lrecset
        jmp     .Lrecstore
.Lrecset:
        movapd  %xmm0, %xmm8
        movapd  %xmm0, %xmm10
.Lrecstore:
        movapd  %xmm8, %xmm13
        testl   %r10d, %r10d
        jz      .Lrecsel                        /* f-1 -> right value  */
        movapd  %xmm10, %xmm13                  /* f   -> left  value  */
.Lrecsel:
        /* ---- smalldens / smallpres floors ---- */
        testl   %eax, %eax
        jnz     .Lrecpchk
        movsd   0x178(%rsp), %xmm14
        maxsd   %xmm14, %xmm13
        jmp     .Lrecout
.Lrecpchk:
        cmpl    $4, %eax
        jne     .Lrecout
        movsd   0x180(%rsp), %xmm14
        maxsd   %xmm14, %xmm13
.Lrecout:
        movsd   %xmm13, (%r9,%rax,8)
        incl    %eax
        cmpl    $7, %eax
        jb      .Lrecvar
        incl    %r10d
        cmpl    $2, %r10d
        jb      .Lrecell

        /*---------------------------------------------------------------
         * 3.  Riemann solver
         *--------------------------------------------------------------*/
        xorpd   %xmm7, %xmm7                    /* 0.0                 */
        /* rhoL */
        movsd   0x10(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Ltiny1
        comisd  0x170(%rsp), %xmm0
        jb      .Lfluxzero
.Ltiny1:
        /* pL */
        movsd   0x30(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Ltiny2
        comisd  0x170(%rsp), %xmm0
        jb      .Lfluxzero
.Ltiny2:
        /* rhoR */
        movsd   0x48(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Ltiny3
        comisd  0x170(%rsp), %xmm0
        jb      .Lfluxzero
.Ltiny3:
        /* pR */
        movsd   0x68(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Lriemann
        comisd  0x170(%rsp), %xmm0
        jb      .Lfluxzero

.Lriemann:
        /* ---- per-side conserved vectors and physical fluxes ---- */
        xorl    %r10d, %r10d                    /* side: 0 L, 1 R      */
.Lsideloop:
        leaq    0x10(%rsp), %rsi                /* state               */
        leaq    0x80(%rsp), %rdi                /* U   (UL)            */
        leaq    0xa8(%rsp), %r9                 /* F   (FL)            */
        leaq    0x130(%rsp), %r8                /* (u, cs)             */
        testl   %r10d, %r10d
        jz      .Lsidego
        addq    $0x38, %rsi                     /* state R             */
        addq    $0x50, %rdi                     /* U   (UR)            */
        addq    $0x50, %r9                      /* F   (FR)            */
        addq    $0x10, %r8
.Lsidego:
        movsd   (%rsi), %xmm0                   /* rho                 */
        movsd   8(%rsi), %xmm1                  /* u                   */
        movsd   16(%rsi), %xmm2                 /* v                   */
        movsd   24(%rsi), %xmm3                 /* w                   */
        movsd   32(%rsi), %xmm4                 /* p                   */
        movsd   40(%rsi), %xmm5                 /* gamma               */
        movsd   48(%rsi), %xmm6                 /* ie                  */
        movsd   %xmm1, (%r8)                    /* u of this side      */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7                    /* cs                  */
        movsd   %xmm7, 8(%r8)
        /* E = 0.5 rho (u^2+v^2+w^2) + ie */
        movapd  %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   .Lk05(%rip), %xmm8
        addsd   %xmm6, %xmm8                    /* E                   */
        /* U */
        movsd   %xmm0, (%rdi)
        movapd  %xmm0, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 8(%rdi)
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 16(%rdi)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 24(%rdi)
        movsd   %xmm8, 32(%rdi)
        /* F */
        movsd   8(%rdi), %xmm9                  /* rho u               */
        movsd   %xmm9, (%r9)
        movapd  %xmm9, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 8(%r9)
        movapd  %xmm9, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 16(%r9)
        movapd  %xmm9, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 24(%r9)
        movapd  %xmm8, %xmm10
        addsd   %xmm4, %xmm10                  /* E + p               */
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 32(%r9)

        incl    %r10d
        cmpl    $2, %r10d
        jb      .Lsideloop

        /* ---- Davis wave speeds ---- */
        movsd   0x130(%rsp), %xmm0
        subsd   0x138(%rsp), %xmm0             /* uL - csL            */
        movsd   0x140(%rsp), %xmm1
        subsd   0x148(%rsp), %xmm1             /* uR - csR            */
        minsd   %xmm1, %xmm0                   /* SL                  */
        movsd   %xmm0, 0x120(%rsp)
        movsd   0x130(%rsp), %xmm2
        addsd   0x138(%rsp), %xmm2             /* uL + csL            */
        movsd   0x140(%rsp), %xmm3
        addsd   0x148(%rsp), %xmm3             /* uR + csR            */
        maxsd   %xmm3, %xmm2                   /* SR                  */
        movsd   %xmm2, 0x128(%rsp)

        /* ---- select HLL (shocked faces) or full solver ---- */
        cmpq    $0, 0x168(%rsp)
        je      .Lhllc
        cmpq    $0, (%r13)                      /* shock of cell f-1   */
        jne     .Lhll
        cmpq    $0, 8(%r13)                     /* shock of cell f     */
        jne     .Lhll
        jmp     .Lhllc

        /* -------------------- HLL -------------------- */
.Lhll:
        movsd   0x120(%rsp), %xmm0             /* SL                  */
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        jbe     .Lhllmid
        jmp     .LcopyFL                        /* SL > 0              */
.Lhllmid:
        movsd   0x128(%rsp), %xmm1             /* SR                  */
        comisd  %xmm7, %xmm1
        jb      .LcopyFR                        /* SR < 0              */
        movapd  %xmm1, %xmm2
        subsd   %xmm0, %xmm2                   /* SR - SL             */
        movapd  %xmm1, %xmm3
        mulsd   %xmm0, %xmm3                   /* SR * SL             */
        xorl    %r8d, %r8d
.Lhllloop:
        movsd   0xa8(%rsp,%r8,8), %xmm4        /* FL[i]               */
        mulsd   %xmm1, %xmm4
        movsd   0xf8(%rsp,%r8,8), %xmm5        /* FR[i]               */
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        movsd   0xd0(%rsp,%r8,8), %xmm6        /* UR[i]               */
        subsd   0x80(%rsp,%r8,8), %xmm6        /* - UL[i]             */
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm4
        divsd   %xmm2, %xmm4                   /* / (SR-SL)           */
        movsd   %xmm4, (%rbp,%r8,8)
        incq    %r8
        cmpq    $5, %r8
        jb      .Lhllloop
        jmp     .Lvisc

        /* -------------------- contact solver -------------------- */
.Lhllc:
        movsd   0x120(%rsp), %xmm0             /* SL                  */
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        jae     .LcopyFL                        /* SL >= 0 -> FL       */
        /* qs */
        movsd   0x128(%rsp), %xmm1             /* SR                  */
        movsd   0x48(%rsp), %xmm2              /* rhoR                */
        movsd   0x140(%rsp), %xmm3             /* uR                  */
        movapd  %xmm1, %xmm4
        subsd   %xmm3, %xmm4                   /* SR - uR             */
        movapd  %xmm2, %xmm5
        mulsd   %xmm4, %xmm5                   /* rhoR (SR-uR)        */
        movsd   0x10(%rsp), %xmm6              /* rhoL                */
        movsd   0x130(%rsp), %xmm8             /* uL                  */
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9                   /* SL - uL             */
        movapd  %xmm6, %xmm10
        mulsd   %xmm9, %xmm10                  /* rhoL (SL-uL)        */
        movapd  %xmm5, %xmm11
        subsd   %xmm10, %xmm11                 /* denominator         */
        movapd  %xmm5, %xmm12
        mulsd   %xmm3, %xmm12                  /* rhoR uR (SR-uR)     */
        movapd  %xmm10, %xmm13
        mulsd   %xmm8, %xmm13                  /* rhoL uL (SL-uL)     */
        subsd   %xmm13, %xmm12
        addsd   0x30(%rsp), %xmm12             /* + pL                */
        subsd   0x68(%rsp), %xmm12             /* - pR                */
        divsd   %xmm11, %xmm12                 /* qs                  */
        movsd   %xmm12, 0x150(%rsp)
        /* ps */
        movapd  %xmm12, %xmm13
        subsd   %xmm8, %xmm13                  /* qs - uL             */
        mulsd   %xmm10, %xmm13
        addsd   0x30(%rsp), %xmm13             /* + pL                */
        movsd   %xmm13, 0x158(%rsp)

        xorpd   %xmm7, %xmm7
        movsd   0x150(%rsp), %xmm0             /* qs                  */
        comisd  %xmm7, %xmm0
        jae     .LstarL
        movsd   0x128(%rsp), %xmm1             /* SR                  */
        comisd  %xmm7, %xmm1
        jae     .LstarR
        jmp     .LcopyFR

        /* ---------- one-sided physical flux ---------- */
.LcopyFL:
        leaq    0xa8(%rsp), %rsi
        jmp     .Lcopy
.LcopyFR:
        leaq    0xf8(%rsp), %rsi
.Lcopy:
        xorl    %r8d, %r8d
.Lcopyloop:
        movsd   (%rsi,%r8,8), %xmm0
        movsd   %xmm0, (%rbp,%r8,8)
        incq    %r8
        cmpq    $5, %r8
        jb      .Lcopyloop
        jmp     .Lvisc

        /* ---------- star states ---------- */
.LstarL:
        movsd   0x120(%rsp), %xmm0             /* S = SL              */
        leaq    0x10(%rsp), %rsi
        leaq    0x80(%rsp), %rdi
        leaq    0xa8(%rsp), %r9
        jmp     .Lstar
.LstarR:
        movsd   0x128(%rsp), %xmm0             /* S = SR              */
        leaq    0x48(%rsp), %rsi
        leaq    0xd0(%rsp), %rdi
        leaq    0xf8(%rsp), %r9
.Lstar:
        movsd   8(%rsi), %xmm1                 /* u                   */
        movsd   0x150(%rsp), %xmm2             /* qs                  */
        movsd   0x158(%rsp), %xmm3             /* ps                  */
        movapd  %xmm0, %xmm4
        subsd   %xmm1, %xmm4                   /* S - u               */
        movapd  %xmm0, %xmm5
        subsd   %xmm2, %xmm5                   /* S - qs              */
        movapd  %xmm4, %xmm6
        divsd   %xmm5, %xmm6                   /* r                   */
        /* mass */
        movsd   (%rsi), %xmm7                  /* rho                 */
        movapd  %xmm7, %xmm8
        mulsd   %xmm6, %xmm8                   /* rho r               */
        movapd  %xmm8, %xmm10
        subsd   (%rdi), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   (%r9), %xmm10
        movsd   %xmm10, 0x00(%rbp)
        /* x momentum */
        movapd  %xmm8, %xmm10
        mulsd   %xmm2, %xmm10                  /* rho r qs            */
        movapd  %xmm10, %xmm11
        subsd   8(%rdi), %xmm11
        mulsd   %xmm0, %xmm11
        addsd   8(%r9), %xmm11
        movsd   %xmm11, 0x08(%rbp)
        /* y momentum */
        movapd  %xmm8, %xmm10
        mulsd   16(%rsi), %xmm10               /* rho v r             */
        movapd  %xmm10, %xmm11
        subsd   16(%rdi), %xmm11
        mulsd   %xmm0, %xmm11
        addsd   16(%r9), %xmm11
        movsd   %xmm11, 0x10(%rbp)
        /* z momentum */
        movapd  %xmm8, %xmm10
        mulsd   24(%rsi), %xmm10               /* rho w r             */
        movapd  %xmm10, %xmm11
        subsd   24(%rdi), %xmm11
        mulsd   %xmm0, %xmm11
        addsd   24(%r9), %xmm11
        movsd   %xmm11, 0x18(%rbp)
        /* energy */
        movsd   32(%rdi), %xmm10               /* E                   */
        mulsd   %xmm6, %xmm10                  /* E r                 */
        movapd  %xmm3, %xmm11
        mulsd   %xmm2, %xmm11                  /* ps qs               */
        movsd   32(%rsi), %xmm12               /* p                   */
        mulsd   %xmm1, %xmm12                  /* p u                 */
        subsd   %xmm12, %xmm11
        divsd   %xmm5, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm11
        subsd   32(%rdi), %xmm11
        mulsd   %xmm0, %xmm11
        addsd   32(%r9), %xmm11
        movsd   %xmm11, 0x20(%rbp)
        jmp     .Lvisc

        /* ---------- zero step-3 flux ---------- */
.Lfluxzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0x00(%rbp)
        movsd   %xmm0, 0x08(%rbp)
        movsd   %xmm0, 0x10(%rbp)
        movsd   %xmm0, 0x18(%rbp)
        movsd   %xmm0, 0x20(%rbp)

        /*---------------------------------------------------------------
         * 4.  artificial viscosity
         *--------------------------------------------------------------*/
.Lvisc:
        leaq    -56(%r12), %rdi                /* cell A = f-1        */
        movq    %r12, %rsi                     /* cell B = f          */
        movsd   8(%rdi), %xmm0                 /* uA                  */
        subsd   8(%rsi), %xmm0                 /* uA - uB             */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   0x188(%rsp), %xmm0             /* nu                  */

        /* mass */
        movsd   (%rdi), %xmm1
        subsd   (%rsi), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x00(%rbp), %xmm1
        movsd   %xmm1, 0x00(%rbp)
        /* x momentum */
        movsd   (%rdi), %xmm1
        mulsd   8(%rdi), %xmm1
        movsd   (%rsi), %xmm2
        mulsd   8(%rsi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x08(%rbp), %xmm1
        movsd   %xmm1, 0x08(%rbp)
        /* y momentum */
        movsd   (%rdi), %xmm1
        mulsd   16(%rdi), %xmm1
        movsd   (%rsi), %xmm2
        mulsd   16(%rsi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x10(%rbp), %xmm1
        movsd   %xmm1, 0x10(%rbp)
        /* z momentum */
        movsd   (%rdi), %xmm1
        mulsd   24(%rdi), %xmm1
        movsd   (%rsi), %xmm2
        mulsd   24(%rsi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x18(%rbp), %xmm1
        movsd   %xmm1, 0x18(%rbp)
        /* energy */
        movsd   8(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%rdi), %xmm1
        mulsd   .Lk05(%rip), %xmm1
        addsd   48(%rdi), %xmm1                /* EA                  */
        movsd   8(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%rsi), %xmm2
        mulsd   .Lk05(%rip), %xmm2
        addsd   48(%rsi), %xmm2                /* EB                  */
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x20(%rbp), %xmm1
        movsd   %xmm1, 0x20(%rbp)

        /* ---- next face ---- */
        addq    $56, %r12
        addq    $8, %r13
        addq    $40, %rbp
        incq    %r14
        cmpq    %r15, %r14
        jle     .Lface

        addq    $472, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section        .rodata
        .p2align 4
.Labsd:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.Lk1:    .double 1.0
.Lk5:    .double 5.0
.Lk6:    .double 6.0
.Lk7:    .double 7.0
.Lk11:   .double 11.0
.Lk025:  .double 0.25
.Lk01:   .double 0.1
.Lk03:   .double 0.3
.Lk06:   .double 0.6
.Lk05:   .double 0.5
.Lk085:  .double 0.85
.Lk075:  .double 0.75
.Lk1312: .double 1.0833333333333333
.Lker:   .double 1e-36
.Lker99: .double 1e-99

        .section        .note.GNU-stack,"",@progbits
