/*
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux);
 *
 *  System V AMD64:  rdi = n,  rsi = q,  rdx = shock,  rcx = hybrid
 *                   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
 *                   xmm3 = cvisc,  r8 = flux
 *
 *  Only SSE2 scalar arithmetic (plus sqrtsd) is used; no external calls.
 */

        .equ F_LSTATE,   0          /* 7 doubles: right-face state of cell f-1 */
        .equ F_L2,      56          /* 7 doubles: scratch                      */
        .equ F_R1,     112          /* 7 doubles: scratch                      */
        .equ F_RSTATE, 168          /* 7 doubles: left-face  state of cell f   */
        .equ F_ALPHA,  224
        .equ F_T0,     232
        .equ F_T1,     240
        .equ F_T2,     248
        .equ F_T3,     256
        .equ F_T4,     264
        .equ F_T5,     272
        .equ F_T6,     280
        .equ F_UL,     288          /* 5 doubles */
        .equ F_UR,     328          /* 5 doubles */
        .equ F_FL,     368          /* 5 doubles */
        .equ F_FR,     408          /* 5 doubles */
        .equ F_TINY,   448
        .equ F_SMALLD, 456
        .equ F_SMALLP, 464
        .equ F_CVISC,  472

        .text

/* =====================================================================
   L_recon : WENO5 reconstruction of one cell
   in :  %rdi = address of cell c (7 doubles)
         %rsi = buffer for the right-face state (7 doubles)
         %rdx = buffer for the left-face  state (7 doubles)
         %rcx = label jumped back to
   clobbers %rax %rdi %rsi %rdx %rcx %r9 %xmm0-%xmm11
   ===================================================================== */
        .p2align 4
L_recon:
        /* ---------- 1) flattening coefficient ------------------------- */
        movsd   88(%rdi), %xmm0             /* p[c+1] */
        subsd   -24(%rdi), %xmm0            /* p[c+1]-p[c-1] */
        andpd   .Labs(%rip), %xmm0          /* d */
        movsd   144(%rdi), %xmm2            /* p[c+2] */
        subsd   -80(%rdi), %xmm2            /* p[c+2]-p[c-2] */
        andpd   .Labs(%rip), %xmm2
        maxsd   .L1em99(%rip), %xmm2        /* den >= 1e-99 */
        movapd  %xmm0, %xmm1
        divsd   %xmm2, %xmm1                /* b */
        movsd   32(%rdi), %xmm2             /* p[c] */
        mulsd   40(%rdi), %xmm2             /* gamma[c]*p[c] */
        movapd  %xmm0, %xmm4
        divsd   %xmm2, %xmm4                /* z */
        movsd   64(%rdi), %xmm0             /* u[c+1] */
        ucomisd 8(%rdi), %xmm0              /* u[c+1] ? u[c] */
        jae     .Lrc_one
        movsd   .L085(%rip), %xmm0
        subsd   %xmm1, %xmm0                /* 0.85 - b */
        divsd   .L010(%rip), %xmm0
        maxsd   .Lzero(%rip), %xmm0
        minsd   .Lone(%rip), %xmm0          /* a1 in [0,1] */
        movsd   .L075(%rip), %xmm2
        subsd   %xmm4, %xmm2                /* 0.75 - z */
        divsd   .L050(%rip), %xmm2
        minsd   .Lone(%rip), %xmm2          /* a2 capped at 1 */
        maxsd   %xmm2, %xmm0
        minsd   .Lone(%rip), %xmm0
        movsd   %xmm0, F_ALPHA(%rsp)
        jmp     .Lrc_next0
.Lrc_one:
        movsd   .Lone(%rip), %xmm0
        movsd   %xmm0, F_ALPHA(%rsp)

        /* ---------- 2) WENO5 reconstruction over the 7 variables ------ */
.Lrc_next0:
        xorl    %eax, %eax
.Lrc_var:
        leaq    (%rdi,%rax,8), %r9          /* address of s2 */
        movsd   -112(%r9), %xmm0            /* s0 */
        movsd   -56(%r9), %xmm1             /* s1 */
        movsd   (%r9), %xmm2                /* s2 */
        movsd   56(%r9), %xmm3              /* s3 */
        movsd   112(%r9), %xmm4             /* s4 */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5                /* 2 s1 */
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                /* s0-2s1+s2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5                /* 4 s1 */
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5                /* 3 s2 */
        addsd   %xmm5, %xmm7                /* s0-4s1+3s2 */
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1312(%rip), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, F_T0(%rsp)           /* b1 */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5                /* 2 s2 */
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6                /* s1-2s2+s3 */
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7                /* s1-s3 */
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1312(%rip), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, F_T1(%rsp)           /* b2 */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5                /* 2 s3 */
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6                /* s2-2s3+s4 */
        movapd  %xmm2, %xmm7
        addsd   %xmm2, %xmm7
        addsd   %xmm2, %xmm7                /* 3 s2 */
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5                /* 4 s3 */
        subsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7                /* 3s2-4s3+s4 */
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1312(%rip), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, F_T2(%rsp)           /* b3 */

        /* tau = |b1-b3| ; c1, c2, c3 */
        movsd   F_T0(%rsp), %xmm5
        subsd   %xmm6, %xmm5
        andpd   .Labs(%rip), %xmm5          /* tau */
        movsd   F_T0(%rsp), %xmm6
        addsd   .L1em36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, F_T3(%rsp)           /* c1 */
        movsd   F_T1(%rsp), %xmm6
        addsd   .L1em36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, F_T4(%rsp)           /* c2 */
        movsd   F_T2(%rsp), %xmm6
        addsd   .L1em36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, F_T5(%rsp)           /* c3 */

        /* right-face stencils */
        movsd   .L2(%rip), %xmm5
        mulsd   %xmm0, %xmm5                /* 2 s0 */
        movsd   .L7(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .L11(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5            /* r1 = (2s0-7s1+11s2)/6 */

        movsd   .L5(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm1, %xmm6
        movsd   .L2(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        divsd   .L6(%rip), %xmm6            /* r2 = (-s1+5s2+2s3)/6 */

        movsd   .L2(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .L5(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        divsd   .L6(%rip), %xmm7            /* r3 = (2s2+5s3-s4)/6 */

        movsd   F_T3(%rsp), %xmm8
        mulsd   .L010(%rip), %xmm8          /* w1 = 0.1 c1 */
        movsd   F_T4(%rsp), %xmm9
        mulsd   .L060(%rip), %xmm9          /* w2 = 0.6 c2 */
        movsd   F_T5(%rsp), %xmm10
        mulsd   .L030(%rip), %xmm10         /* w3 = 0.3 c3 */
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11              /* WS */
        mulsd   %xmm5, %xmm8
        mulsd   %xmm6, %xmm9
        mulsd   %xmm7, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        divsd   %xmm11, %xmm8               /* qr */
        movsd   %xmm8, F_T6(%rsp)

        /* left-face stencils */
        movsd   .L5(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm0, %xmm5
        movsd   .L2(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5            /* l1 = (-s0+5s1+2s2)/6 */

        movsd   .L2(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   .L5(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm3, %xmm6
        divsd   .L6(%rip), %xmm6            /* l2 = (2s1+5s2-s3)/6 */

        movsd   .L11(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .L7(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm7
        movsd   .L2(%rip), %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        divsd   .L6(%rip), %xmm7            /* l3 = (11s2-7s3+2s4)/6 */

        movsd   F_T3(%rsp), %xmm8
        mulsd   .L030(%rip), %xmm8          /* 0.3 c1 */
        movsd   F_T4(%rsp), %xmm9
        mulsd   .L060(%rip), %xmm9          /* 0.6 c2 */
        movsd   F_T5(%rsp), %xmm10
        mulsd   .L010(%rip), %xmm10         /* 0.1 c3 */
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11              /* WS */
        mulsd   %xmm5, %xmm8
        mulsd   %xmm6, %xmm9
        mulsd   %xmm7, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        divsd   %xmm11, %xmm8               /* ql */

        /* blending with the cell value */
        movsd   F_ALPHA(%rsp), %xmm0        /* alpha */
        movapd  %xmm0, %xmm1
        mulsd   %xmm8, %xmm1                /* alpha*ql */
        movsd   .Lone(%rip), %xmm3
        subsd   %xmm0, %xmm3                /* 1-alpha */
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm1                /* ql mixed */
        movsd   F_T6(%rsp), %xmm4
        movapd  %xmm0, %xmm3
        mulsd   %xmm4, %xmm3                /* alpha*qr */
        movsd   .Lone(%rip), %xmm5
        subsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm3                /* qr mixed */

        /* monotonicity: (qr-s2)*(s2-ql) <= 0 -> both = s2 */
        movapd  %xmm3, %xmm5
        subsd   %xmm2, %xmm5                /* qr - s2 */
        movapd  %xmm2, %xmm6
        subsd   %xmm1, %xmm6                /* s2 - ql */
        mulsd   %xmm6, %xmm5
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm5
        jbe     .Lrc_mono
        movsd   %xmm3, (%rsi,%rax,8)
        movsd   %xmm1, (%rdx,%rax,8)
        jmp     .Lrc_next
.Lrc_mono:
        movsd   %xmm2, (%rsi,%rax,8)
        movsd   %xmm2, (%rdx,%rax,8)
.Lrc_next:
        incq    %rax
        cmpq    $7, %rax
        jl      .Lrc_var

        /* floors for density and pressure of both face states */
        movsd   F_SMALLD(%rsp), %xmm0
        maxsd   (%rsi), %xmm0
        movsd   %xmm0, (%rsi)
        movsd   F_SMALLD(%rsp), %xmm0
        maxsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdx)
        movsd   F_SMALLP(%rsp), %xmm0
        maxsd   32(%rsi), %xmm0
        movsd   %xmm0, 32(%rsi)
        movsd   F_SMALLP(%rsp), %xmm0
        maxsd   32(%rdx), %xmm0
        movsd   %xmm0, 32(%rdx)

        jmp     *%rcx

/* =====================================================================
   void ni_faceflux(...)
   ===================================================================== */
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $512, %rsp

        movq    %rdi, %r13
        incq    %r13                    /* number of faces = n+1 */
        movq    %rcx, %rbx              /* hybrid */
        movq    %rdx, %r12              /* &shock[0] (element k = cell k-1) */
        movq    %rsi, %r14
        addq    $168, %r14              /* base address of cell f */
        movq    %r8, %r15               /* &flux face f */
        movsd   %xmm0, F_TINY(%rsp)
        movsd   %xmm1, F_SMALLD(%rsp)
        movsd   %xmm2, F_SMALLP(%rsp)
        movsd   %xmm3, F_CVISC(%rsp)

        .p2align 4
L_face:
        /* ---- reconstruction of cell f-1 (right-face state) ---- */
        leaq    -56(%r14), %rdi
        leaq    F_LSTATE(%rsp), %rsi
        leaq    F_L2(%rsp), %rdx
        leaq    .Lret1(%rip), %rcx
        jmp     L_recon
.Lret1:
        /* ---- reconstruction of cell f (left-face state) ---- */
        movq    %r14, %rdi
        leaq    F_R1(%rsp), %rsi
        leaq    F_RSTATE(%rsp), %rdx
        leaq    .Lret2(%rip), %rcx
        jmp     L_recon
.Lret2:

        /* ---- 3) Riemann solver ------------------------------------- */
        movsd   F_LSTATE(%rsp), %xmm0
        minsd   F_LSTATE+32(%rsp), %xmm0
        minsd   F_RSTATE(%rsp), %xmm0
        minsd   F_RSTATE+32(%rsp), %xmm0
        ucomisd F_TINY(%rsp), %xmm0
        jb      L_zero_flux

        /* sound speeds */
        movsd   F_LSTATE+32(%rsp), %xmm0
        mulsd   F_LSTATE+40(%rsp), %xmm0
        divsd   F_LSTATE(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, F_T0(%rsp)               /* cL */
        movsd   F_RSTATE+32(%rsp), %xmm1
        mulsd   F_RSTATE+40(%rsp), %xmm1
        divsd   F_RSTATE(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, F_T1(%rsp)               /* cR */

        /* conserved vectors and physical fluxes for both sides */
        leaq    F_LSTATE(%rsp), %rdi
        leaq    F_UL(%rsp), %rsi
        leaq    F_FL(%rsp), %rdx
        movl    $2, %eax
L_side:
        movsd   (%rdi), %xmm4                   /* rho */
        movsd   8(%rdi), %xmm0                  /* u */
        movsd   16(%rdi), %xmm1                 /* v */
        movsd   24(%rdi), %xmm2                 /* w */
        movsd   %xmm4, (%rsi)
        movapd  %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 8(%rsi)                  /* rho u */
        movapd  %xmm4, %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, 16(%rsi)                 /* rho v */
        movapd  %xmm4, %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 24(%rsi)                 /* rho w */
        movapd  %xmm0, %xmm3
        mulsd   %xmm3, %xmm3                    /* u^2 */
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3
        movapd  %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm3                    /* u^2+v^2+w^2 */
        mulsd   %xmm4, %xmm3
        mulsd   .Lhalf(%rip), %xmm3
        addsd   48(%rdi), %xmm3
        movsd   %xmm3, 32(%rsi)                 /* energy */

        movsd   (%rsi), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm5, (%rdx)                   /* F0 = rho u */
        movsd   8(%rsi), %xmm5
        mulsd   %xmm0, %xmm5
        addsd   32(%rdi), %xmm5
        movsd   %xmm5, 8(%rdx)                  /* F1 = rho u u + p */
        movsd   16(%rsi), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm5, 16(%rdx)                 /* F2 */
        movsd   24(%rsi), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm5, 24(%rdx)                 /* F3 */
        movsd   32(%rsi), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   32(%rdi), %xmm6
        mulsd   %xmm0, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 32(%rdx)                 /* F4 = (E+p) u */
        addq    $168, %rdi
        addq    $40, %rsi
        addq    $40, %rdx
        decl    %eax
        jnz     L_side

        /* SL, SR (Davis) */
        movsd   F_LSTATE+8(%rsp), %xmm0         /* uL */
        movapd  %xmm0, %xmm4
        subsd   F_T0(%rsp), %xmm4               /* uL-cL */
        movsd   F_RSTATE+8(%rsp), %xmm2         /* uR */
        movapd  %xmm2, %xmm3
        subsd   F_T1(%rsp), %xmm3               /* uR-cR */
        minsd   %xmm3, %xmm4                    /* SL */
        addsd   F_T0(%rsp), %xmm0               /* uL+cL */
        addsd   F_T1(%rsp), %xmm2               /* uR+cR */
        maxsd   %xmm2, %xmm0                    /* SR */
        movapd  %xmm0, %xmm5

        /* select scheme */
        testq   %rbx, %rbx
        jz      .Lplain
        movq    (%r12), %rax                    /* shock flag of cell f-1 */
        orq     8(%r12), %rax                   /* shock flag of cell f   */
        jnz     .Lhshock
.Lplain:
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm4
        jae     L_use_FL                        /* SL >= 0 */
        ucomisd %xmm2, %xmm5
        jb      L_use_FR                        /* SR <  0 */
        jmp     L_star
.Lhshock:
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm4
        ja      L_use_FL                        /* SL >  0 */
        ucomisd %xmm2, %xmm5
        jb      L_use_FR                        /* SR <  0 */
        jmp     L_hll

L_use_FL:
        leaq    F_FL(%rsp), %rsi
        jmp     L_copy5
L_use_FR:
        leaq    F_FR(%rsp), %rsi
L_copy5:
        movq    %r15, %rdi
        movl    $5, %ecx
.Lc5:
        movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lc5
        jmp     L_visc

        /* HLL flux: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
L_hll:
        movapd  %xmm5, %xmm0
        subsd   %xmm4, %xmm0
        movsd   %xmm0, F_T2(%rsp)               /* SR - SL */
        movapd  %xmm5, %xmm0
        mulsd   %xmm4, %xmm0
        movsd   %xmm0, F_T3(%rsp)               /* SR * SL */
        leaq    F_FL(%rsp), %rsi
        leaq    F_FR(%rsp), %rdi
        leaq    F_UL(%rsp), %rax
        leaq    F_UR(%rsp), %r8
        movq    %r15, %r9
        movl    $5, %ecx
.Lhlll:
        movsd   (%rsi), %xmm0
        mulsd   %xmm5, %xmm0                    /* SR*FL */
        movsd   (%rdi), %xmm1
        mulsd   %xmm4, %xmm1                    /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   (%r8), %xmm1
        subsd   (%rax), %xmm1                   /* UR - UL */
        mulsd   F_T3(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   F_T2(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %rax
        addq    $8, %r8
        addq    $8, %r9
        decl    %ecx
        jnz     .Lhlll
        jmp     L_visc

        /* two-shock / star-state flux */
L_star:
        movsd   %xmm4, F_T3(%rsp)               /* SL */
        movsd   %xmm5, F_T4(%rsp)               /* SR */
        movapd  %xmm4, %xmm0
        subsd   F_LSTATE+8(%rsp), %xmm0
        mulsd   F_LSTATE(%rsp), %xmm0           /* mL = rhoL (SL-uL) */
        movapd  %xmm5, %xmm1
        subsd   F_RSTATE+8(%rsp), %xmm1
        mulsd   F_RSTATE(%rsp), %xmm1           /* mR = rhoR (SR-uR) */
        movapd  %xmm1, %xmm2
        mulsd   F_RSTATE+8(%rsp), %xmm2         /* mR uR */
        movapd  %xmm0, %xmm3
        mulsd   F_LSTATE+8(%rsp), %xmm3         /* mL uL */
        subsd   %xmm3, %xmm2
        addsd   F_LSTATE+32(%rsp), %xmm2
        subsd   F_RSTATE+32(%rsp), %xmm2        /* mR uR - mL uL + pL - pR */
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3                    /* mR - mL */
        divsd   %xmm3, %xmm2                    /* qs */
        movsd   %xmm2, F_T1(%rsp)
        /* ps = mL (qs-uL) + pL */
        movapd  %xmm2, %xmm3
        subsd   F_LSTATE+8(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   F_LSTATE+32(%rsp), %xmm3
        movsd   %xmm3, F_T2(%rsp)
        /* choose side: left with S = SL if qs >= 0, else right with S = SR */
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm2
        jb      .Lsr
        leaq    F_LSTATE(%rsp), %rsi
        leaq    F_UL(%rsp), %r8
        leaq    F_FL(%rsp), %r9
        movsd   F_T3(%rsp), %xmm0               /* S = SL */
        jmp     .Lsgo
.Lsr:
        leaq    F_RSTATE(%rsp), %rsi
        leaq    F_UR(%rsp), %r8
        leaq    F_FR(%rsp), %r9
        movsd   F_T4(%rsp), %xmm0               /* S = SR */
.Lsgo:
        movsd   %xmm0, F_T0(%rsp)               /* S */
        movsd   8(%rsi), %xmm1                  /* u */
        movapd  %xmm0, %xmm2
        subsd   %xmm1, %xmm2                    /* k = S - u */
        subsd   F_T1(%rsp), %xmm0               /* d = S - qs */
        movsd   (%rsi), %xmm3
        mulsd   %xmm2, %xmm3
        divsd   %xmm0, %xmm3                    /* U*0 = rho k / d */
        movapd  %xmm3, %xmm4
        mulsd   F_T1(%rsp), %xmm4               /* U*1 = rho k / d * qs */
        movsd   16(%rsi), %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm0, %xmm5                    /* U*2 */
        movsd   24(%rsi), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm0, %xmm6                    /* U*3 */
        movsd   32(%r8), %xmm7                  /* conserved energy */
        mulsd   %xmm2, %xmm7                    /* E k */
        movsd   F_T2(%rsp), %xmm8
        mulsd   F_T1(%rsp), %xmm8               /* ps qs */
        addsd   %xmm8, %xmm7
        movsd   32(%rsi), %xmm8                 /* pressure */
        mulsd   %xmm1, %xmm8                    /* p u */
        subsd   %xmm8, %xmm7
        divsd   %xmm0, %xmm7                    /* U*4 = (E k + ps qs - p u)/d */

        /* flux = F + S (U* - U) */
        movsd   (%r8), %xmm1
        movsd   %xmm3, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   F_T0(%rsp), %xmm2
        addsd   (%r9), %xmm2
        movsd   %xmm2, 0(%r15)

        movsd   8(%r8), %xmm1
        movsd   %xmm4, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   F_T0(%rsp), %xmm2
        addsd   8(%r9), %xmm2
        movsd   %xmm2, 8(%r15)

        movsd   16(%r8), %xmm1
        movsd   %xmm5, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   F_T0(%rsp), %xmm2
        addsd   16(%r9), %xmm2
        movsd   %xmm2, 16(%r15)

        movsd   24(%r8), %xmm1
        movsd   %xmm6, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   F_T0(%rsp), %xmm2
        addsd   24(%r9), %xmm2
        movsd   %xmm2, 24(%r15)

        movsd   32(%r8), %xmm1
        movsd   %xmm7, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   F_T0(%rsp), %xmm2
        addsd   32(%r9), %xmm2
        movsd   %xmm2, 32(%r15)
        jmp     L_visc

L_zero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

        /* ---- 4) artificial viscosity -------------------------------- */
L_visc:
        movsd   F_CVISC(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      L_next
        /* nu = cvisc * max(uA - uB, 0) */
        movsd   -48(%r14), %xmm1               /* uA */
        subsd   8(%r14), %xmm1                 /* uA - uB */
        maxsd   .Lzero(%rip), %xmm1
        mulsd   %xmm0, %xmm1                   /* nu */

        /* add nu * (U_A - U_B) to the flux (load-add-store) */

        /* component 0 : rhoA - rhoB */
        movsd   -56(%r14), %xmm2
        subsd   0(%r14), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0(%r15), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 0(%r15)

        /* component 1 : rhoA uA - rhoB uB */
        movsd   -56(%r14), %xmm2
        mulsd   -48(%r14), %xmm2
        movsd   0(%r14), %xmm3
        mulsd   8(%r14), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   8(%r15), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 8(%r15)

        /* component 2 : rhoA vA - rhoB vB */
        movsd   -56(%r14), %xmm2
        mulsd   -40(%r14), %xmm2
        movsd   0(%r14), %xmm3
        mulsd   16(%r14), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   16(%r15), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 16(%r15)

        /* component 3 : rhoA wA - rhoB wB */
        movsd   -56(%r14), %xmm2
        mulsd   -32(%r14), %xmm2
        movsd   0(%r14), %xmm3
        mulsd   24(%r14), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   24(%r15), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 24(%r15)

        /* component 4 : TA - TB */
        movsd   -48(%r14), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   -40(%r14), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%r14), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   -56(%r14), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   -8(%r14), %xmm2                /* TA */

        movsd   8(%r14), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r14), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r14), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        mulsd   0(%r14), %xmm3
        mulsd   .Lhalf(%rip), %xmm3
        addsd   48(%r14), %xmm3                /* TB */
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   32(%r15), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 32(%r15)

L_next:
        addq    $56, %r14
        addq    $40, %r15
        addq    $8, %r12
        decq    %r13
        jnz     L_face

        addq    $512, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
        .p2align 3
.Lzero:     .double 0.0
.Lone:      .double 1.0
.Lhalf:     .double 0.5
.Lquarter:  .double 0.25
.Lc1312:    .double 1.0833333333333333
.L010:      .double 0.1
.L030:      .double 0.3
.L050:      .double 0.5
.L060:      .double 0.6
.L075:      .double 0.75
.L085:      .double 0.85
.L1em36:    .double 1.0e-36
.L1em99:    .double 1.0e-99
.L2:        .double 2.0
.L5:        .double 5.0
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
