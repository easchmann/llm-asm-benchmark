/* ni_faceflux -- x86-64 assembly implementation (GNU as, AT&T syntax) */

        .set    FLUXP, 0
        .set    SHOCKP, 8
        .set    TINY, 16
        .set    SDENS, 24
        .set    SPRES, 32
        .set    CVISC, 40
        .set    HYBRID, 48
        /* scratch slots for Riemann solver */
        .set    UL0, 56
        .set    UL1, 64
        .set    UL2, 72
        .set    UL3, 80
        .set    UL4, 88
        .set    FL0, 96
        .set    FL1, 104
        .set    FL2, 112
        .set    FL3, 120
        .set    FL4, 128
        .set    UR0, 136
        .set    UR1, 144
        .set    UR2, 152
        .set    UR3, 160
        .set    UR4, 168
        .set    FR0, 176
        .set    FR1, 184
        .set    FR2, 192
        .set    FR3, 200
        .set    FR4, 208
        .set    CLS, 216
        .set    CRS, 224

        .text
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        movq    %rdi, %rbx                  /* n */
        movq    %rsi, %r12                  /* q */
        movq    %rdx, %r10                  /* shock */
        movq    %rcx, %r11                  /* hybrid */
        movq    %r8,  %r9                   /* flux */
        /* allocate: header(240) + 120*(n+2) bytes, rounded to 16 */
        leaq    2(%rdi), %rdx
        imulq   $120, %rdx, %rdx
        addq    $255, %rdx
        andq    $-16, %rdx
        subq    %rdx, %rsp
        movq    %r9, FLUXP(%rsp)
        movq    %r10, SHOCKP(%rsp)
        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SDENS(%rsp)
        movsd   %xmm2, SPRES(%rsp)
        movsd   %xmm3, CVISC(%rsp)
        movq    %r11, HYBRID(%rsp)
        leaq    240(%rsp), %rbp             /* flat[0..n+1] */
        leaq    2(%rbx), %rdx               /* n2 = n+2 */
        leaq    (%rbp,%rdx,8), %r13         /* left[0..n+1][7] */
        imulq   $56, %rdx, %rax
        leaq    (%r13,%rax), %r14           /* right[0..n+1][7] */

/* ----------------------------------------------------------------
   Step 1: flattening coefficient, cell c = i-1, i = 0..n+1
   ---------------------------------------------------------------- */
        xorl    %ecx, %ecx
        leaq    2(%rbx), %rdx
.Lflatten:
        leaq    2(%rcx), %rax
        imulq   $56, %rax, %rax
        leaq    (%r12,%rax), %rsi           /* q base of cell c */
        /* d1 = |p[c+1] - p[c-1]| */
        movsd   88(%rsi), %xmm0
        movsd   -24(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        andpd   ABSMASK(%rip), %xmm0
        /* d2 = |p[c+2] - p[c-2]| */
        movsd   144(%rsi), %xmm1
        movsd   -80(%rsi), %xmm2
        subsd   %xmm2, %xmm1
        andpd   ABSMASK(%rip), %xmm1
        /* b = d1 / max(d2, 1e-99) */
        movapd  %xmm1, %xmm2
        maxsd   EPS99(%rip), %xmm2
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3
        /* a = clamp((0.85 - b)/0.10, 0, 1) */
        movsd   C085(%rip), %xmm4
        subsd   %xmm3, %xmm4
        divsd   C010(%rip), %xmm4
        minsd   ONES(%rip), %xmm4
        maxsd   ZEROD(%rip), %xmm4
        /* z = d1 / (gamma[c]*p[c]) */
        movsd   40(%rsi), %xmm5
        mulsd   32(%rsi), %xmm5
        movapd  %xmm0, %xmm6
        divsd   %xmm5, %xmm6
        movsd   C075(%rip), %xmm5
        subsd   %xmm6, %xmm5
        divsd   C050(%rip), %xmm5
        minsd   ONES(%rip), %xmm5
        /* if u[c+1] < u[c]: g = max(a, that); else g = 1 */
        movsd   64(%rsi), %xmm6
        comisd  8(%rsi), %xmm6
        movapd  %xmm4, %xmm7
        maxsd   %xmm5, %xmm7
        movsd   ONES(%rip), %xmm3
        jnb     .Lflkeep
        movapd  %xmm7, %xmm3
.Lflkeep:
        minsd   ONES(%rip), %xmm3
        movsd   %xmm3, (%rbp,%rcx,8)
        incq    %rcx
        cmpq    %rdx, %rcx
        jb      .Lflatten

/* ----------------------------------------------------------------
   Step 2: WENO face states for cell c = i-1, i = 0..n+1, k = 0..6
   s_j = variable k of cell c-2+j lives at q + 56*i + 56*j + 8*k
   ---------------------------------------------------------------- */
        xorl    %ecx, %ecx
.Lst2c:
        imulq   $56, %rcx, %rax
        leaq    (%r12,%rax), %r8            /* s0 pointer */
        leaq    (%r13,%rax), %rsi           /* left[i][k] */
        leaq    (%r14,%rax), %rdi           /* right[i][k] */
        xorl    %r10d, %r10d
.Lst2k:
        movsd   (%r8), %xmm0                /* s0 */
        movsd   56(%r8), %xmm1              /* s1 */
        movsd   112(%r8), %xmm2             /* s2 */
        movsd   168(%r8), %xmm3             /* s3 */
        movsd   224(%r8), %xmm4             /* s4 */
        /* differences e0..e3 */
        movapd  %xmm0, %xmm5
        subsd   %xmm1, %xmm5                /* e0 */
        movapd  %xmm1, %xmm6
        subsd   %xmm2, %xmm6                /* e1 */
        movapd  %xmm2, %xmm7
        subsd   %xmm3, %xmm7                /* e2 */
        movapd  %xmm3, %xmm8
        subsd   %xmm4, %xmm8                /* e3 */
        /* b1 = 13/12*(e0-e1)^2 + 1/4*(e0-3e1)^2
           (s0 - 2s1 + s2 = e0 - e1 ; s0 - 4s1 + 3s2 = e0 - 3e1) */
        movapd  %xmm5, %xmm9
        subsd   %xmm6, %xmm9
        movapd  %xmm5, %xmm11
        subsd   %xmm6, %xmm11
        subsd   %xmm6, %xmm11
        subsd   %xmm6, %xmm11               /* e0 - 3e1 */
        movapd  %xmm9, %xmm12
        mulsd   %xmm9, %xmm12
        mulsd   C1312(%rip), %xmm12
        movapd  %xmm11, %xmm13
        mulsd   %xmm11, %xmm13
        mulsd   C025(%rip), %xmm13
        addsd   %xmm13, %xmm12              /* b1 */
        /* b2 = 13/12*(e1-e2)^2 + 1/4*(e1+e2)^2 */
        movapd  %xmm6, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm6, %xmm10
        addsd   %xmm7, %xmm10
        movapd  %xmm9, %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   C1312(%rip), %xmm13
        movapd  %xmm10, %xmm14
        mulsd   %xmm10, %xmm14
        mulsd   C025(%rip), %xmm14
        addsd   %xmm14, %xmm13              /* b2 */
        /* b3 = 13/12*(e2-e3)^2 + 1/4*(3e2-e3)^2
           (s2 - 2s3 + s4 = e2 - e3 ; 3s2 - 4s3 + s4 = 3e2 - e3) */
        movapd  %xmm7, %xmm9
        subsd   %xmm8, %xmm9
        movapd  %xmm7, %xmm11
        addsd   %xmm7, %xmm11
        addsd   %xmm7, %xmm11
        subsd   %xmm8, %xmm11               /* 3e2 - e3 */
        movapd  %xmm9, %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   C1312(%rip), %xmm14
        movapd  %xmm11, %xmm15
        mulsd   %xmm11, %xmm15
        mulsd   C025(%rip), %xmm15
        addsd   %xmm15, %xmm14              /* b3 */
        /* tau = |b1 - b3| */
        movapd  %xmm12, %xmm9
        subsd   %xmm14, %xmm9
        andpd   ABSMASK(%rip), %xmm9
        /* ck = 1 + tau/(bk + 1e-36) */
        movapd  %xmm9, %xmm15
        movapd  %xmm12, %xmm10
        addsd   EPS36(%rip), %xmm10
        divsd   %xmm10, %xmm15
        addsd   ONES(%rip), %xmm15          /* c1 */
        movapd  %xmm9, %xmm11
        movapd  %xmm13, %xmm10
        addsd   EPS36(%rip), %xmm10
        divsd   %xmm10, %xmm11
        addsd   ONES(%rip), %xmm11          /* c2 */
        movapd  %xmm14, %xmm10
        addsd   EPS36(%rip), %xmm10
        movapd  %xmm9, %xmm12
        divsd   %xmm10, %xmm12
        addsd   ONES(%rip), %xmm12          /* c3 */
        /* right weights (0.1, 0.6, 0.3), normalized */
        movapd  %xmm15, %xmm10
        mulsd   W01(%rip), %xmm10
        movapd  %xmm11, %xmm13
        mulsd   W06(%rip), %xmm13
        movapd  %xmm12, %xmm14
        mulsd   W03(%rip), %xmm14
        movapd  %xmm10, %xmm8
        addsd   %xmm13, %xmm8
        addsd   %xmm14, %xmm8
        divsd   %xmm8, %xmm10
        divsd   %xmm8, %xmm13
        divsd   %xmm8, %xmm14
        /* r = w1*R1 + w2*R2 + w3*R3 -> xmm9 */
        movapd  %xmm0, %xmm5
        addsd   %xmm0, %xmm5                /* 2s0 */
        movapd  %xmm1, %xmm6
        mulsd   C7(%rip), %xmm6             /* 7s1 */
        movapd  %xmm2, %xmm7
        mulsd   C11(%rip), %xmm7            /* 11s2 */
        subsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        divsd   C6(%rip), %xmm5             /* R1 */
        mulsd   %xmm10, %xmm5
        movapd  %xmm5, %xmm9
        movapd  %xmm2, %xmm5
        mulsd   C5(%rip), %xmm5             /* 5s2 */
        subsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm3, %xmm6                /* 2s3 */
        addsd   %xmm6, %xmm5
        divsd   C6(%rip), %xmm5             /* R2 */
        mulsd   %xmm13, %xmm5
        addsd   %xmm5, %xmm9
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5                /* 2s2 */
        movapd  %xmm3, %xmm6
        mulsd   C5(%rip), %xmm6             /* 5s3 */
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   C6(%rip), %xmm5             /* R3 */
        mulsd   %xmm14, %xmm5
        addsd   %xmm5, %xmm9                /* r */
        /* left weights (0.3, 0.6, 0.1), normalized */
        movapd  %xmm15, %xmm10
        mulsd   W03(%rip), %xmm10
        movapd  %xmm11, %xmm13
        mulsd   W06(%rip), %xmm13
        movapd  %xmm12, %xmm14
        mulsd   W01(%rip), %xmm14
        movapd  %xmm10, %xmm7
        addsd   %xmm13, %xmm7
        addsd   %xmm14, %xmm7
        divsd   %xmm7, %xmm10
        divsd   %xmm7, %xmm13
        divsd   %xmm7, %xmm14
        /* l = w1*L1 + w2*L2 + w3*L3 -> xmm8 */
        movapd  %xmm1, %xmm5
        mulsd   C5(%rip), %xmm5             /* 5s1 */
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6                /* 2s2 */
        addsd   %xmm6, %xmm5
        divsd   C6(%rip), %xmm5             /* L1 */
        mulsd   %xmm10, %xmm5
        movapd  %xmm5, %xmm8
        movapd  %xmm2, %xmm5
        mulsd   C5(%rip), %xmm5             /* 5s2 */
        movapd  %xmm1, %xmm6
        addsd   %xmm1, %xmm6                /* 2s1 */
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   C6(%rip), %xmm5             /* L2 */
        mulsd   %xmm13, %xmm5
        addsd   %xmm5, %xmm8
        movapd  %xmm2, %xmm5
        mulsd   C11(%rip), %xmm5            /* 11s2 */
        movapd  %xmm3, %xmm6
        mulsd   C7(%rip), %xmm6             /* 7s3 */
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm4, %xmm6                /* 2s4 */
        addsd   %xmm6, %xmm5
        divsd   C6(%rip), %xmm5             /* L3 */
        mulsd   %xmm14, %xmm5
        addsd   %xmm5, %xmm8                /* l */
        /* flattening blend: l = fl*l + (1-fl)*s2 ; r likewise */
        movsd   (%rbp,%rcx,8), %xmm5        /* flat[c] */
        movsd   ONES(%rip), %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm8, %xmm7
        mulsd   %xmm5, %xmm7
        movapd  %xmm2, %xmm10
        mulsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm7               /* l' */
        movapd  %xmm9, %xmm11
        mulsd   %xmm5, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   %xmm6, %xmm12
        addsd   %xmm12, %xmm11              /* r' */
        /* limiter: if (r'-s2)*(s2-l') <= 0 then l'=r'=s2 */
        movapd  %xmm11, %xmm13
        subsd   %xmm2, %xmm13
        movapd  %xmm2, %xmm14
        subsd   %xmm7, %xmm14
        mulsd   %xmm14, %xmm13
        comisd  ZEROD(%rip), %xmm13
        ja      .Lst2st
        movapd  %xmm2, %xmm7
        movapd  %xmm2, %xmm11
.Lst2st:
        movsd   %xmm7, (%rsi)
        movsd   %xmm11, (%rdi)
        addq    $8, %r8
        addq    $8, %rsi
        addq    $8, %rdi
        incq    %r10
        cmpq    $7, %r10
        jb      .Lst2k
        incq    %rcx
        cmpq    %rdx, %rcx
        jb      .Lst2c

/* clamp rho and p in all face states */
        xorl    %ecx, %ecx
.Lclamp:
        imulq   $56, %rcx, %rax
        leaq    (%r13,%rax), %rsi
        leaq    (%r14,%rax), %rdi
        movsd   (%rsi), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, (%rsi)
        movsd   32(%rsi), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, 32(%rsi)
        movsd   (%rdi), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, (%rdi)
        movsd   32(%rdi), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        incq    %rcx
        cmpq    %rdx, %rcx
        jb      .Lclamp

/* ----------------------------------------------------------------
   Step 3 + 4: Riemann flux per face f = 0..n and viscosity
   L state = right[f-1]  (slot f),  R state = left[f]  (slot f+1)
   ---------------------------------------------------------------- */
        xorl    %ecx, %ecx
.Lriemann:
        imulq   $56, %rcx, %rax
        leaq    (%r14,%rax), %rsi           /* L primitives */
        leaq    56(%r13,%rax), %rdi         /* R primitives */
        movq    FLUXP(%rsp), %r9
        imulq   $40, %rcx, %r10
        addq    %r10, %r9                   /* flux of face f */
        movsd   (%rsi), %xmm0               /* rho_L */
        movsd   8(%rsi), %xmm1              /* u_L */
        movsd   16(%rsi), %xmm2             /* v_L */
        movsd   24(%rsi), %xmm3             /* w_L */
        movsd   32(%rsi), %xmm4             /* p_L */
        movsd   40(%rsi), %xmm5             /* gamma_L */
        movsd   48(%rsi), %xmm6             /* re_L */
        movsd   (%rdi), %xmm8               /* rho_R */
        movsd   8(%rdi), %xmm9              /* u_R */
        movsd   16(%rdi), %xmm10            /* v_R */
        movsd   24(%rdi), %xmm11            /* w_R */
        movsd   32(%rdi), %xmm12            /* p_R */
        movsd   40(%rdi), %xmm13            /* gamma_R */
        movsd   48(%rdi), %xmm14            /* re_R */
        /* if min(rho_L, rho_R, p_L, p_R) < tiny -> zero flux */
        movapd  %xmm0, %xmm7
        minsd   %xmm8, %xmm7
        minsd   %xmm4, %xmm7
        minsd   %xmm12, %xmm7
        comisd  TINY(%rsp), %xmm7
        jb      .Lzero
        /* sound speeds */
        movapd  %xmm5, %xmm15
        mulsd   %xmm4, %xmm15
        divsd   %xmm0, %xmm15
        sqrtsd  %xmm15, %xmm15              /* c_L */
        movsd   %xmm15, CLS(%rsp)
        movapd  %xmm13, %xmm5
        mulsd   %xmm12, %xmm5
        divsd   %xmm8, %xmm5
        sqrtsd  %xmm5, %xmm5                /* c_R */
        movsd   %xmm5, CRS(%rsp)
        /* U_L and F_L */
        movapd  %xmm0, %xmm15
        mulsd   %xmm1, %xmm15
        movsd   %xmm15, UL1(%rsp)
        movsd   %xmm15, FL0(%rsp)
        mulsd   %xmm1, %xmm15
        addsd   %xmm4, %xmm15
        movsd   %xmm15, FL1(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, UL2(%rsp)
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FL2(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, UL3(%rsp)
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, FL3(%rsp)
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm7
        movapd  %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   HALF(%rip), %xmm7
        addsd   %xmm6, %xmm7                /* E_L */
        movsd   %xmm0, UL0(%rsp)
        movsd   %xmm7, UL4(%rsp)
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, FL4(%rsp)
        /* U_R and F_R */
        movapd  %xmm8, %xmm15
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, UR1(%rsp)
        movsd   %xmm15, FR0(%rsp)
        mulsd   %xmm9, %xmm15
        addsd   %xmm12, %xmm15
        movsd   %xmm15, FR1(%rsp)
        movapd  %xmm8, %xmm5
        mulsd   %xmm10, %xmm5
        movsd   %xmm5, UR2(%rsp)
        mulsd   %xmm9, %xmm5
        movsd   %xmm5, FR2(%rsp)
        movapd  %xmm8, %xmm5
        mulsd   %xmm11, %xmm5
        movsd   %xmm5, UR3(%rsp)
        mulsd   %xmm9, %xmm5
        movsd   %xmm5, FR3(%rsp)
        movapd  %xmm9, %xmm7
        mulsd   %xmm9, %xmm7
        movapd  %xmm10, %xmm5
        mulsd   %xmm10, %xmm5
        addsd   %xmm5, %xmm7
        movapd  %xmm11, %xmm5
        mulsd   %xmm11, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm8, %xmm7
        mulsd   HALF(%rip), %xmm7
        addsd   %xmm14, %xmm7               /* E_R */
        movsd   %xmm8, UR0(%rsp)
        movsd   %xmm7, UR4(%rsp)
        addsd   %xmm12, %xmm7
        mulsd   %xmm9, %xmm7
        movsd   %xmm7, FR4(%rsp)
        /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
        movapd  %xmm1, %xmm13
        subsd   CLS(%rsp), %xmm13
        movapd  %xmm9, %xmm15
        subsd   CRS(%rsp), %xmm15
        minsd   %xmm15, %xmm13              /* SL */
        movsd   CLS(%rsp), %xmm7
        addsd   %xmm1, %xmm7
        movsd   CRS(%rsp), %xmm15
        addsd   %xmm9, %xmm15
        maxsd   %xmm15, %xmm7               /* SR */
        /* solver selection */
        cmpq    $0, HYBRID(%rsp)
        je      .Luw
        movq    SHOCKP(%rsp), %rax
        cmpq    $0, (%rax,%rcx,8)           /* shock[f]   (cell f-1) */
        jne     .Lhll
        cmpq    $0, 8(%rax,%rcx,8)          /* shock[f+1] (cell f)   */
        jne     .Lhll
.Luw:
        comisd  ZEROD(%rip), %xmm13
        jae     .Ltakel                     /* SL >= 0 -> F_L */
        comisd  ZEROD(%rip), %xmm7
        jb      .Ltaker                     /* SR < 0 -> F_R */
        /* fall through: HLLC */
.Lhllc:
        movapd  %xmm13, %xmm5
        subsd   %xmm1, %xmm5
        mulsd   %xmm0, %xmm5                /* lm = rho_L*(SL - u_L) */
        movapd  %xmm7, %xmm15
        subsd   %xmm9, %xmm15
        mulsd   %xmm8, %xmm15               /* rm = rho_R*(SR - u_R) */
        movapd  %xmm15, %xmm6
        mulsd   %xmm9, %xmm6                /* rm*uR */
        movapd  %xmm5, %xmm2
        mulsd   %xmm1, %xmm2                /* lm*uL */
        subsd   %xmm2, %xmm6
        addsd   %xmm4, %xmm6
        subsd   %xmm12, %xmm6
        movapd  %xmm15, %xmm2
        subsd   %xmm5, %xmm2
        divsd   %xmm2, %xmm6                /* qs */
        movapd  %xmm5, %xmm2
        movapd  %xmm6, %xmm0
        subsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm2
        addsd   %xmm4, %xmm2                /* ps */
        comisd  ZEROD(%rip), %xmm6
        jb      .LhllcR                     /* qs < 0 -> K = R */
        /* K = L, S = SL (xmm13) */
        movapd  %xmm13, %xmm5
        subsd   %xmm1, %xmm5                /* nk */
        movapd  %xmm13, %xmm15
        subsd   %xmm6, %xmm15               /* dk */
        movsd   UL0(%rsp), %xmm3
        mulsd   %xmm5, %xmm3
        divsd   %xmm15, %xmm3               /* a = rho_K*nk/dk */
        movapd  %xmm3, %xmm0
        subsd   UL0(%rsp), %xmm0
        mulsd   %xmm13, %xmm0
        addsd   FL0(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movapd  %xmm3, %xmm0
        mulsd   %xmm6, %xmm0
        subsd   UL1(%rsp), %xmm0
        mulsd   %xmm13, %xmm0
        addsd   FL1(%rsp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   UL2(%rsp), %xmm0
        movapd  %xmm0, %xmm4
        mulsd   %xmm5, %xmm0
        divsd   %xmm15, %xmm0
        subsd   %xmm4, %xmm0
        mulsd   %xmm13, %xmm0
        addsd   FL2(%rsp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   UL3(%rsp), %xmm0
        movapd  %xmm0, %xmm4
        mulsd   %xmm5, %xmm0
        divsd   %xmm15, %xmm0
        subsd   %xmm4, %xmm0
        mulsd   %xmm13, %xmm0
        addsd   FL3(%rsp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   UL4(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        movapd  %xmm2, %xmm4
        mulsd   %xmm6, %xmm4
        addsd   %xmm4, %xmm0
        movsd   32(%rsi), %xmm4             /* p_L */
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm0
        divsd   %xmm15, %xmm0
        subsd   UL4(%rsp), %xmm0
        mulsd   %xmm13, %xmm0
        addsd   FL4(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lvisc
.LhllcR:
        /* K = R, S = SR (xmm7) */
        movapd  %xmm7, %xmm5
        subsd   %xmm9, %xmm5                /* nk */
        movapd  %xmm7, %xmm15
        subsd   %xmm6, %xmm15               /* dk */
        movapd  %xmm8, %xmm3
        mulsd   %xmm5, %xmm3
        divsd   %xmm15, %xmm3               /* a = rho_K*nk/dk */
        movapd  %xmm3, %xmm0
        subsd   %xmm8, %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FR0(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movapd  %xmm3, %xmm0
        mulsd   %xmm6, %xmm0
        subsd   UR1(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FR1(%rsp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   UR2(%rsp), %xmm0
        movapd  %xmm0, %xmm4
        mulsd   %xmm5, %xmm0
        divsd   %xmm15, %xmm0
        subsd   %xmm4, %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FR2(%rsp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   UR3(%rsp), %xmm0
        movapd  %xmm0, %xmm4
        mulsd   %xmm5, %xmm0
        divsd   %xmm15, %xmm0
        subsd   %xmm4, %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FR3(%rsp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   UR4(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        movapd  %xmm2, %xmm4
        mulsd   %xmm6, %xmm4
        addsd   %xmm4, %xmm0
        movapd  %xmm12, %xmm4
        mulsd   %xmm9, %xmm4
        subsd   %xmm4, %xmm0
        divsd   %xmm15, %xmm0
        subsd   UR4(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FR4(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lvisc
.Lzero:
        xorps   %xmm0, %xmm0
        movups  %xmm0, (%r9)
        movups  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)
        /* fall through */
.Lvisc:
        /* artificial viscosity: F += cvisc*max(uA-uB,0)*(C_A - C_B) */
        movq    CVISC(%rsp), %rax
        testq   %rax, %rax
        jz      .Lnext
        imulq   $56, %rcx, %r10
        leaq    112(%r12,%r10), %r8         /* q cell A = f-1 */
        leaq    168(%r12,%r10), %r11        /* q cell B = f   */
        movsd   8(%r8), %xmm0
        subsd   8(%r11), %xmm0
        maxsd   ZEROD(%rip), %xmm0
        mulsd   CVISC(%rsp), %xmm0          /* nu */
        /* mass */
        movsd   (%r8), %xmm1
        subsd   (%r11), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%r9), %xmm1
        movsd   %xmm1, (%r9)
        /* x-momentum */
        movsd   (%r8), %xmm1
        mulsd   8(%r8), %xmm1
        movsd   (%r11), %xmm2
        mulsd   8(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   8(%r9), %xmm1
        movsd   %xmm1, 8(%r9)
        /* y-momentum */
        movsd   (%r8), %xmm1
        mulsd   16(%r8), %xmm1
        movsd   (%r11), %xmm2
        mulsd   16(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   16(%r9), %xmm1
        movsd   %xmm1, 16(%r9)
        /* z-momentum */
        movsd   (%r8), %xmm1
        mulsd   24(%r8), %xmm1
        movsd   (%r11), %xmm2
        mulsd   24(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   24(%r9), %xmm1
        movsd   %xmm1, 24(%r9)
        /* energy */
        movsd   8(%r8), %xmm1
        mulsd   8(%r8), %xmm1
        movsd   16(%r8), %xmm2
        mulsd   16(%r8), %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r8), %xmm2
        mulsd   24(%r8), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%r8), %xmm1
        mulsd   HALF(%rip), %xmm1
        addsd   48(%r8), %xmm1              /* E_A */
        movsd   8(%r11), %xmm3
        mulsd   8(%r11), %xmm3
        movsd   16(%r11), %xmm4
        mulsd   16(%r11), %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r11), %xmm4
        mulsd   24(%r11), %xmm4
        addsd   %xmm4, %xmm3
        mulsd   (%r11), %xmm3
        mulsd   HALF(%rip), %xmm3
        addsd   48(%r11), %xmm3             /* E_B */
        subsd   %xmm3, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   32(%r9), %xmm1
        movsd   %xmm1, 32(%r9)
.Lnext:
        incq    %rcx
        cmpq    %rbx, %rcx
        jbe     .Lriemann
.Ldone:
        leaq    2(%rbx), %rdx
        imulq   $120, %rdx, %rdx
        addq    $255, %rdx
        andq    $-16, %rdx
        addq    %rdx, %rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
/* hybrid HLL with shock detector */
.Lhll:
        comisd  ZEROD(%rip), %xmm13
        ja      .Ltakel                     /* SL > 0 -> F_L */
        comisd  ZEROD(%rip), %xmm7
        jb      .Ltaker                     /* SR < 0 -> F_R */
        /* fall through */
.Lhllf:
        /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
        movapd  %xmm7, %xmm0
        mulsd   %xmm13, %xmm0               /* SR*SL */
        movapd  %xmm7, %xmm4
        subsd   %xmm13, %xmm4               /* SR - SL */
        xorl    %eax, %eax
.Lhllloop:
        movsd   FL0(%rsp,%rax,8), %xmm5
        mulsd   %xmm7, %xmm5                /* SR*F_L[v] */
        movsd   FR0(%rsp,%rax,8), %xmm10
        mulsd   %xmm13, %xmm10              /* SL*F_R[v] */
        movsd   UR0(%rsp,%rax,8), %xmm11
        movsd   UL0(%rsp,%rax,8), %xmm12
        subsd   %xmm12, %xmm11              /* U_R[v]-U_L[v] */
        mulsd   %xmm0, %xmm11
        subsd   %xmm10, %xmm5
        addsd   %xmm11, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, (%r9,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      .Lhllloop
        jmp     .Lvisc
.Ltakel:
        movups  FL0(%rsp), %xmm0
        movups  %xmm0, (%r9)
        movups  FL2(%rsp), %xmm0
        movups  %xmm0, 16(%r9)
        movsd   FL4(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lvisc
.Ltaker:
        movups  FR0(%rsp), %xmm0
        movups  %xmm0, (%r9)
        movups  FR2(%rsp), %xmm0
        movups  %xmm0, 16(%r9)
        movsd   FR4(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Lvisc

        .section .rodata
        .p2align 4
ABSMASK:        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
ONES:           .double 1.0
ZEROD:          .double 0.0
HALF:           .double 0.5
C1312:          .double 1.0833333333333333333   /* 13/12 */
C025:           .double 0.25
EPS36:          .double 1e-36
EPS99:          .double 1e-99
C085:           .double 0.85
C010:           .double 0.10
C075:           .double 0.75
C050:           .double 0.50
C5:             .double 5.0
C6:             .double 6.0
C7:             .double 7.0
C11:            .double 11.0
W01:            .double 0.1
W03:            .double 0.3
W06:            .double 0.6
