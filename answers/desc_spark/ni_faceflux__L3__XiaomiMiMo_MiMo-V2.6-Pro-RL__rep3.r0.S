# ---------------------------------------------------------------------------
#  ni_faceflux(n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux)
#
#  stack frame (rsp relative)
#      0.. 32  : U_L[5]     (+ 40 slack used for SL)
#     48.. 80  : F_L[5]     (+ 88 slack used for SR)
#     96..128  : U_R[5]
#    144..176  : F_R[5]
#    184       : qs        232 : ps
#    136,144   : recon right/left scratch
#    192..224  : star[5]
#    240..288  : CurLeft[7]      (left face state of cell c)
#    304..352  : NextRight[7]    (right face state of cell c)
#    368..416  : PrevRight[7]    (right face state of cell c-1)  <- %rbp
#    424       : tiny   432 : smalldens  440 : smallpres  448 : cvisc
# ---------------------------------------------------------------------------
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
        pushq   %r15
        subq    $456, %rsp

        movq    %rdi, %r9                 /* n               */
        movq    %r8, %r14                 /* flux            */
        movq    %rdx, %r15                /* shock           */
        movq    %rcx, %r13                /* hybrid          */
        movsd   %xmm0, 424(%rsp)          /* tiny            */
        movsd   %xmm1, 432(%rsp)          /* smalldens       */
        movsd   %xmm2, 440(%rsp)          /* smallpres       */
        movsd   %xmm3, 448(%rsp)          /* cvisc           */
        leaq    368(%rsp), %rbp           /* PrevRight[]     */
        leaq    112(%rsi), %rbx           /* cell c = -1     */
        movq    $-1, %r12                 /* c = -1          */

# ===========================================================================
        .p2align 4
.Lcell:
        # ---------------- step 1 : flattening coefficient ---------------
        movsd   88(%rbx), %xmm0           /* p[c+1]                */
        subsd   -24(%rbx), %xmm0          /* p[c+1]-p[c-1]         */
        movsd   %xmm0, %xmm1
        andpd   .Labs(%rip), %xmm1        /* d                     */
        movsd   144(%rbx), %xmm2          /* p[c+2]                */
        subsd   -80(%rbx), %xmm2          /* p[c+2]-p[c-2]         */
        andpd   .Labs(%rip), %xmm2
        maxsd   .Leps99(%rip), %xmm2      /* max(|..|,1e-99)       */
        movapd  %xmm1, %xmm4
        divsd   %xmm2, %xmm4              /* b                     */
        movsd   40(%rbx), %xmm5           /* gamma[c]              */
        mulsd   32(%rbx), %xmm5           /* gamma[c]*p[c]         */
        divsd   %xmm5, %xmm1              /* z                     */
        movsd   .Lone(%rip), %xmm0        /* coefficient = 1       */
        movsd   64(%rbx), %xmm7           /* u[c+1]                */
        comisd  8(%rbx), %xmm7            /* u[c+1] ? u[c]         */
        jae     .Lco_done
        movsd   .L085(%rip), %xmm2
        subsd   %xmm4, %xmm2              /* 0.85 - b              */
        divsd   .L01(%rip), %xmm2         /* /0.10                 */
        minsd   .Lone(%rip), %xmm2
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm2              /* clamp to [0,1]        */
        movsd   .L075(%rip), %xmm3
        subsd   %xmm1, %xmm3              /* 0.75 - z              */
        divsd   .L05(%rip), %xmm3         /* /0.50                 */
        minsd   .Lone(%rip), %xmm3        /* capped at 1           */
        maxsd   %xmm3, %xmm2
        minsd   .Lone(%rip), %xmm2        /* capped at 1           */
        movapd  %xmm2, %xmm0
.Lco_done:
        movapd  %xmm0, %xmm13             /* co (kept over var loop) */

        # ---------------- step 2 : WENO-Z reconstruction ---------------
        xorq    %rax, %rax                /* rax = 8*v             */
        .p2align 4
.Lvar:
        movsd   (%rbx,%rax), %xmm2        /* s2                    */
        movapd  %xmm2, %xmm12
        movsd   -112(%rbx,%rax), %xmm0    /* s0                    */
        movsd   -56(%rbx,%rax), %xmm1     /* s1                    */
        movsd   56(%rbx,%rax), %xmm3      /* s3                    */
        movsd   112(%rbx,%rax), %xmm4     /* s4                    */

        # ---- b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5              /* 2 s1                  */
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6              /* s0-2s1+s2             */
        mulsd   %xmm6, %xmm6
        mulsd   .L1312(%rip), %xmm6
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5              /* 4 s1                  */
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7              /* s0-4s1                */
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 3 s2                  */
        addsd   %xmm5, %xmm7              /* s0-4s1+3s2            */
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6              /* b1                    */
        movsd   %xmm6, 0(%rsp)

        # ---- b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2 s2                  */
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6              /* s1-2s2+s3             */
        mulsd   %xmm6, %xmm6
        mulsd   .L1312(%rip), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6              /* b2                    */
        movsd   %xmm6, 8(%rsp)

        # ---- b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5              /* 2 s3                  */
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6              /* s2-2s3+s4             */
        mulsd   %xmm6, %xmm6
        mulsd   .L1312(%rip), %xmm6
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5              /* 4 s3                  */
        movapd  %xmm2, %xmm7
        addsd   %xmm2, %xmm7
        addsd   %xmm2, %xmm7              /* 3 s2                  */
        subsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7              /* 3s2-4s3+s4            */
        mulsd   %xmm7, %xmm7
        mulsd   .Lquarter(%rip), %xmm7
        addsd   %xmm7, %xmm6              /* b3                    */
        movsd   %xmm6, 16(%rsp)

        # ---- tau and c1,c2,c3
        movsd   0(%rsp), %xmm5
        subsd   %xmm6, %xmm5
        andpd   .Labs(%rip), %xmm5        /* tau                   */
        movsd   0(%rsp), %xmm6
        addsd   .Leps36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 32(%rsp)           /* c1                    */
        movsd   8(%rsp), %xmm6
        addsd   .Leps36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lone(%rip), %xmm7
        movsd   %xmm7, 40(%rsp)           /* c2                    */
        movsd   16(%rsp), %xmm6
        addsd   .Leps36(%rip), %xmm6
        divsd   %xmm6, %xmm5
        addsd   .Lone(%rip), %xmm5
        movsd   %xmm5, 48(%rsp)           /* c3                    */

        # ---- right face stencils
        movapd  %xmm0, %xmm5
        addsd   %xmm0, %xmm5              /* 2 s0                  */
        movapd  %xmm1, %xmm6
        mulsd   .Lseven(%rip), %xmm6      /* 7 s1                  */
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Leleven(%rip), %xmm6     /* 11 s2                 */
        addsd   %xmm6, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 56(%rsp)           /* r1                    */

        movapd  %xmm2, %xmm5
        mulsd   .Lfive(%rip), %xmm5       /* 5 s2                  */
        subsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm3, %xmm6              /* 2 s3                  */
        addsd   %xmm6, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 64(%rsp)           /* r2                    */

        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5              /* 2 s2                  */
        movapd  %xmm3, %xmm6
        mulsd   .Lfive(%rip), %xmm6       /* 5 s3                  */
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 72(%rsp)           /* r3                    */

        # ---- right weights 0.1c1, 0.6c2, 0.3c3
        movsd   32(%rsp), %xmm5
        mulsd   .L01(%rip), %xmm5
        movsd   40(%rsp), %xmm6
        mulsd   .L06(%rip), %xmm6
        movsd   48(%rsp), %xmm7
        mulsd   .L03(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   56(%rsp), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   64(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm7, %xmm9
        mulsd   72(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        divsd   %xmm5, %xmm8
        movsd   %xmm8, 136(%rsp)          /* right value           */

        # ---- left face stencils
        movapd  %xmm1, %xmm5
        mulsd   .Lfive(%rip), %xmm5       /* 5 s1                  */
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6              /* 2 s2                  */
        addsd   %xmm6, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 96(%rsp)           /* l1                    */

        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5              /* 2 s1                  */
        movapd  %xmm2, %xmm6
        mulsd   .Lfive(%rip), %xmm6       /* 5 s2                  */
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 104(%rsp)          /* l2                    */

        movapd  %xmm2, %xmm5
        mulsd   .Leleven(%rip), %xmm5     /* 11 s2                 */
        movapd  %xmm3, %xmm6
        mulsd   .Lseven(%rip), %xmm6      /* 7 s3                  */
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm4, %xmm6              /* 2 s4                  */
        addsd   %xmm6, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movsd   %xmm5, 112(%rsp)          /* l3                    */

        # ---- left weights 0.3c1, 0.6c2, 0.1c3
        movsd   32(%rsp), %xmm5
        mulsd   .L03(%rip), %xmm5
        movsd   40(%rsp), %xmm6
        mulsd   .L06(%rip), %xmm6
        movsd   48(%rsp), %xmm7
        mulsd   .L01(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   96(%rsp), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   104(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm7, %xmm9
        mulsd   112(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        divsd   %xmm5, %xmm8
        movsd   %xmm8, 144(%rsp)          /* left value            */

        # ---- flatten: value = co*value + (1-co)*s2
        movsd   136(%rsp), %xmm5
        mulsd   %xmm13, %xmm5
        movsd   .Lone(%rip), %xmm6
        subsd   %xmm13, %xmm6             /* (1-co)                */
        movapd  %xmm6, %xmm7
        mulsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm5
        movsd   %xmm5, 136(%rsp)
        movsd   144(%rsp), %xmm8
        mulsd   %xmm13, %xmm8
        movapd  %xmm6, %xmm7
        mulsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 144(%rsp)

        # ---- extrema limiter
        movapd  %xmm5, %xmm9               /* right - s2            */
        subsd   %xmm12, %xmm9
        movapd  %xmm12, %xmm10             /* s2 - left             */
        subsd   %xmm8, %xmm10
        mulsd   %xmm10, %xmm9
        xorpd   %xmm11, %xmm11
        comisd  %xmm11, %xmm9
        jbe     .Llimit_reset
        jmp     .Llimit_done
.Llimit_reset:
        movsd   %xmm12, 136(%rsp)
        movsd   %xmm12, 144(%rsp)
.Llimit_done:

        # ---- floors
        testq   %rax, %rax
        jne     .Lfl1
        movsd   432(%rsp), %xmm9           /* smalldens            */
        movsd   136(%rsp), %xmm10
        maxsd   %xmm9, %xmm10
        movsd   %xmm10, 136(%rsp)
        movsd   144(%rsp), %xmm10
        maxsd   %xmm9, %xmm10
        movsd   %xmm10, 144(%rsp)
.Lfl1:
        cmpq    $32, %rax
        jne     .Lfl2
        movsd   440(%rsp), %xmm9           /* smallpres            */
        movsd   136(%rsp), %xmm10
        maxsd   %xmm9, %xmm10
        movsd   %xmm10, 136(%rsp)
        movsd   144(%rsp), %xmm10
        maxsd   %xmm9, %xmm10
        movsd   %xmm10, 144(%rsp)
.Lfl2:

        # ---- store face states
        movsd   136(%rsp), %xmm5
        movsd   %xmm5, 304(%rsp,%rax)      /* NextRight[v]         */
        movsd   144(%rsp), %xmm5
        movsd   %xmm5, 240(%rsp,%rax)      /* CurLeft[v]           */

        addq    $8, %rax
        cmpq    $56, %rax
        jb      .Lvar

        # ---------------- face f = c (only if c >= 0) ------------------
        testq   %r12, %r12
        js      .Lstore

        movq    %r12, %r10
        leaq    (%r10,%r10,4), %r10        /* 5*c                   */
        leaq    (%r14,%r10,8), %r10        /* &flux[5*f]            */

        # ---- tiny test
        movsd   0(%rbp), %xmm0             /* rhoL                  */
        minsd   240(%rsp), %xmm0           /* rhoR                  */
        minsd   32(%rbp), %xmm0            /* pL                    */
        minsd   272(%rsp), %xmm0           /* pR                    */
        comisd  424(%rsp), %xmm0
        jb      .Lzeroflux

        # ---- left side : U_L , F_L
        movsd   0(%rbp), %xmm0             /* rhoL                  */
        movsd   %xmm0, 0(%rsp)
        movsd   8(%rbp), %xmm1             /* uL                    */
        movapd  %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 8(%rsp)             /* rho u                 */
        movsd   16(%rbp), %xmm3            /* vL                    */
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 16(%rsp)
        movsd   24(%rbp), %xmm5            /* wL                    */
        movapd  %xmm0, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   %xmm6, 24(%rsp)
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   48(%rbp), %xmm7            /* + eint                */
        movsd   %xmm7, 32(%rsp)            /* E                     */
        movsd   %xmm2, 48(%rsp)            /* F0                    */
        movapd  %xmm2, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   32(%rbp), %xmm8
        movsd   %xmm8, 56(%rsp)            /* F1                    */
        movsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 64(%rsp)
        movsd   %xmm6, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 72(%rsp)
        movsd   %xmm7, %xmm8
        addsd   32(%rbp), %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 80(%rsp)            /* F4                    */
        movsd   40(%rbp), %xmm9            /* gammaL                */
        mulsd   32(%rbp), %xmm9
        divsd   0(%rbp), %xmm9
        sqrtsd  %xmm9, %xmm9               /* csL                   */
        movsd   %xmm1, %xmm10
        subsd   %xmm9, %xmm10
        movsd   %xmm10, 40(%rsp)           /* uL-csL                */
        addsd   %xmm9, %xmm1
        movsd   %xmm1, 88(%rsp)            /* uL+csL                */

        # ---- right side : U_R , F_R
        movsd   240(%rsp), %xmm0           /* rhoR                  */
        movsd   %xmm0, 96(%rsp)
        movsd   248(%rsp), %xmm1           /* uR                    */
        movapd  %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 104(%rsp)
        movsd   256(%rsp), %xmm3           /* vR                    */
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 112(%rsp)
        movsd   264(%rsp), %xmm5           /* wR                    */
        movapd  %xmm0, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   %xmm6, 120(%rsp)
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   288(%rsp), %xmm7
        movsd   %xmm7, 128(%rsp)           /* E                     */
        movsd   %xmm2, 144(%rsp)
        movapd  %xmm2, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   272(%rsp), %xmm8
        movsd   %xmm8, 152(%rsp)
        movsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 160(%rsp)
        movsd   %xmm6, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 168(%rsp)
        movsd   %xmm7, %xmm8
        addsd   272(%rsp), %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 176(%rsp)
        movsd   280(%rsp), %xmm9
        mulsd   272(%rsp), %xmm9
        divsd   240(%rsp), %xmm9
        sqrtsd  %xmm9, %xmm9
        movsd   248(%rsp), %xmm10
        movapd  %xmm10, %xmm11
        subsd   %xmm9, %xmm11              /* uR-csR                */
        addsd   %xmm9, %xmm10              /* uR+csR                */
        movsd   40(%rsp), %xmm0
        minsd   %xmm11, %xmm0
        movsd   %xmm0, 40(%rsp)            /* SL                    */
        movsd   88(%rsp), %xmm1
        maxsd   %xmm10, %xmm1
        movsd   %xmm1, 88(%rsp)            /* SR                    */

        # ---- hybrid / HLLC selection
        testq   %r13, %r13
        jz      .Lhllc
        movq    (%r15,%r12,8), %rax        /* shock[f-1]            */
        testq   %rax, %rax
        jne     .Lhybrid
        movq    8(%r15,%r12,8), %rax       /* shock[f]              */
        testq   %rax, %rax
        jne     .Lhybrid
        .p2align 4
.Lhllc:
        xorpd   %xmm5, %xmm5
        movsd   40(%rsp), %xmm0            /* SL                    */
        comisd  %xmm5, %xmm0
        jae     .Lmode0
        movsd   88(%rsp), %xmm0            /* SR                    */
        comisd  %xmm5, %xmm0
        jb      .Lmode1
        # ---- HLLC
        movsd   40(%rsp), %xmm0            /* SL                    */
        subsd   8(%rbp), %xmm0
        mulsd   0(%rbp), %xmm0             /* mL                    */
        movsd   88(%rsp), %xmm1            /* SR                    */
        subsd   248(%rsp), %xmm1
        mulsd   240(%rsp), %xmm1           /* mR                    */
        movapd  %xmm1, %xmm2
        mulsd   248(%rsp), %xmm2           /* mR uR                 */
        movapd  %xmm0, %xmm3
        mulsd   8(%rbp), %xmm3             /* mL uL                 */
        subsd   %xmm3, %xmm2
        addsd   32(%rbp), %xmm2            /* + pL                  */
        subsd   272(%rsp), %xmm2           /* - pR                  */
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3               /* mR - mL               */
        divsd   %xmm3, %xmm2
        movsd   %xmm2, 184(%rsp)           /* qs                    */
        movapd  %xmm2, %xmm3
        subsd   8(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   32(%rbp), %xmm3
        movsd   %xmm3, 232(%rsp)           /* ps                    */
        xorpd   %xmm5, %xmm5
        comisd  %xmm5, %xmm2
        jae     .LuseL
        # ---- right side
        movsd   88(%rsp), %xmm6            /* S = SR                */
        leaq    96(%rsp), %r8
        leaq    144(%rsp), %r11
        movsd   184(%rsp), %xmm0           /* qs                    */
        movapd  %xmm6, %xmm1
        subsd   248(%rsp), %xmm1           /* k                     */
        movapd  %xmm6, %xmm2
        subsd   %xmm0, %xmm2               /* d                     */
        movsd   240(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3               /* rho k / d             */
        movsd   %xmm3, 192(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 200(%rsp)           /* star1                 */
        movapd  %xmm3, %xmm4
        mulsd   256(%rsp), %xmm4
        movsd   %xmm4, 208(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   264(%rsp), %xmm4
        movsd   %xmm4, 216(%rsp)
        movsd   128(%rsp), %xmm4           /* E                     */
        mulsd   %xmm1, %xmm4
        movsd   232(%rsp), %xmm5           /* ps                    */
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        movsd   272(%rsp), %xmm5
        mulsd   248(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 224(%rsp)
        jmp     .Lstarwrite
        .p2align 4
.LuseL:
        movsd   40(%rsp), %xmm6            /* S = SL                */
        leaq    0(%rsp), %r8
        leaq    48(%rsp), %r11
        movsd   184(%rsp), %xmm0           /* qs                    */
        movapd  %xmm6, %xmm1
        subsd   8(%rbp), %xmm1             /* k                     */
        movapd  %xmm6, %xmm2
        subsd   %xmm0, %xmm2               /* d                     */
        movsd   0(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        movsd   %xmm3, 192(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 200(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   16(%rbp), %xmm4
        movsd   %xmm4, 208(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   24(%rbp), %xmm4
        movsd   %xmm4, 216(%rsp)
        movsd   32(%rsp), %xmm4            /* E                     */
        mulsd   %xmm1, %xmm4
        movsd   232(%rsp), %xmm5           /* ps                    */
        mulsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        movsd   32(%rbp), %xmm5
        mulsd   8(%rbp), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 224(%rsp)
        .p2align 4
.Lstarwrite:
        xorq    %rcx, %rcx
.Lstarloop:
        movsd   192(%rsp,%rcx), %xmm0      /* star[v]               */
        subsd   (%r8,%rcx), %xmm0          /* star - U              */
        mulsd   %xmm6, %xmm0               /* S*(..)                */
        addsd   (%r11,%rcx), %xmm0         /* + F                   */
        movsd   %xmm0, (%r10,%rcx)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jb      .Lstarloop
        jmp     .Lvisc

        .p2align 4
.Lhybrid:
        xorpd   %xmm5, %xmm5
        movsd   40(%rsp), %xmm0            /* SL                    */
        comisd  %xmm5, %xmm0
        ja      .Lmode0
        movsd   88(%rsp), %xmm0            /* SR                    */
        comisd  %xmm5, %xmm0
        jb      .Lmode1
        # ---- plain HLL
        movsd   88(%rsp), %xmm6            /* SR                    */
        movsd   40(%rsp), %xmm7            /* SL                    */
        movapd  %xmm6, %xmm8
        mulsd   %xmm7, %xmm8               /* SR*SL                 */
        movapd  %xmm6, %xmm9
        subsd   %xmm7, %xmm9               /* SR-SL                 */
        xorq    %rcx, %rcx
.Lhllloop:
        movsd   48(%rsp,%rcx), %xmm0       /* FL                    */
        mulsd   %xmm6, %xmm0
        movsd   144(%rsp,%rcx), %xmm1      /* FR                    */
        mulsd   %xmm7, %xmm1
        subsd   %xmm1, %xmm0
        movsd   96(%rsp,%rcx), %xmm1       /* UR - UL               */
        subsd   0(%rsp,%rcx), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, (%r10,%rcx)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jb      .Lhllloop
        jmp     .Lvisc

        .p2align 4
.Lmode0:
        movsd   48(%rsp), %xmm0
        movsd   %xmm0, (%r10)
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   80(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

        .p2align 4
.Lmode1:
        movsd   144(%rsp), %xmm0
        movsd   %xmm0, (%r10)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   168(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

        .p2align 4
.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r10)
        movsd   %xmm0, 8(%r10)
        movsd   %xmm0, 16(%r10)
        movsd   %xmm0, 24(%r10)
        movsd   %xmm0, 32(%r10)

        # ---------------- step 4 : linear viscosity -------------------
.Lvisc:
        movsd   448(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        je      .Lstore                    /* cvisc == 0            */
        leaq    -56(%rbx), %rdi            /* cell A = f-1          */
        movsd   -48(%rbx), %xmm2           /* uA                    */
        subsd   8(%rbx), %xmm2             /* uA - uB               */
        maxsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2               /* nu                    */
        # UA - UB
        movsd   0(%rdi), %xmm3
        subsd   0(%rbx), %xmm3
        movsd   0(%rdi), %xmm4
        mulsd   8(%rdi), %xmm4
        movsd   0(%rbx), %xmm5
        mulsd   8(%rbx), %xmm5
        subsd   %xmm5, %xmm4
        movsd   0(%rdi), %xmm5
        mulsd   16(%rdi), %xmm5
        movsd   0(%rbx), %xmm6
        mulsd   16(%rbx), %xmm6
        subsd   %xmm6, %xmm5
        movsd   0(%rdi), %xmm6
        mulsd   24(%rdi), %xmm6
        movsd   0(%rbx), %xmm7
        mulsd   24(%rbx), %xmm7
        subsd   %xmm7, %xmm6
        movsd   8(%rdi), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%rdi), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   24(%rdi), %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   0(%rdi), %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   48(%rdi), %xmm7            /* EA                    */
        movsd   8(%rbx), %xmm8
        mulsd   %xmm8, %xmm8
        movsd   16(%rbx), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movsd   24(%rbx), %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   0(%rbx), %xmm8
        mulsd   .Lhalf(%rip), %xmm8
        addsd   48(%rbx), %xmm8            /* EB                    */
        subsd   %xmm8, %xmm7               /* EA - EB               */
        # flux += nu * (UA - UB)
        mulsd   %xmm2, %xmm3
        movsd   (%r10), %xmm1
        addsd   %xmm3, %xmm1
        movsd   %xmm1, (%r10)
        mulsd   %xmm2, %xmm4
        movsd   8(%r10), %xmm1
        addsd   %xmm4, %xmm1
        movsd   %xmm1, 8(%r10)
        mulsd   %xmm2, %xmm5
        movsd   16(%r10), %xmm1
        addsd   %xmm5, %xmm1
        movsd   %xmm1, 16(%r10)
        mulsd   %xmm2, %xmm6
        movsd   24(%r10), %xmm1
        addsd   %xmm6, %xmm1
        movsd   %xmm1, 24(%r10)
        mulsd   %xmm2, %xmm7
        movsd   32(%r10), %xmm1
        addsd   %xmm7, %xmm1
        movsd   %xmm1, 32(%r10)

        # ---------------- advance to the next cell -------------------
.Lstore:
        movaps  304(%rsp), %xmm0
        movaps  %xmm0, 368(%rsp)
        movaps  320(%rsp), %xmm1
        movaps  %xmm1, 384(%rsp)
        movaps  336(%rsp), %xmm2
        movaps  %xmm2, 400(%rsp)
        movsd   352(%rsp), %xmm3
        movsd   %xmm3, 416(%rsp)

        addq    $56, %rbx
        addq    $1, %r12
        cmpq    %r9, %r12
        jle     .Lcell

        addq    $456, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

# ===========================================================================
        .section .rodata
        .p2align 4
.Labs:  .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lone:          .double 1.0
.Lhalf:         .double 0.5
.Lquarter:      .double 0.25
.L1312:         .double 1.0833333333333333
.Lfive:         .double 5.0
.Lsix:          .double 6.0
.Lseven:        .double 7.0
.Leleven:       .double 11.0
.L01:           .double 0.1
.L03:           .double 0.3
.L05:           .double 0.5
.L06:           .double 0.6
.L075:          .double 0.75
.L085:          .double 0.85
.Leps36:        .double 1e-36
.Leps99:        .double 1e-99
