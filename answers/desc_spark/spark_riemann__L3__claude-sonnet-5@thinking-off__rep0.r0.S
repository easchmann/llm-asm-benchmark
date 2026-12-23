/* spark_riemann: HLLC/HLLE Riemann solver for SPARK-like scheme
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV x86-64 calling convention:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    /* keep tiny in a safe spot on stack (xmm0) */
    sub $16, %rsp
    movsd %xmm0, (%rsp)

    /* loop f = 0 .. n inclusive */
    xorq %r12, %r12          /* r12 = f */

    /* restore pointers from stack as needed each iteration; use registers:
       We'll reload n, qm, qp, shock, hybrid, flux into registers below loop.
       stack layout (from rsp growing up, after our pushes):
       [rsp+0]  tiny (8 bytes) + padding -> we used 16 bytes but only 8 used
       [rsp+16] r9 (flux)
       [rsp+24] r8 (hybrid)
       [rsp+32] rcx (shock)
       [rsp+40] rdx (qp)
       [rsp+48] rsi (qm)
       [rsp+56] rdi (n)
    */

.Lloop:
    movq 56(%rsp), %rax       /* n */
    cmpq %rax, %r12
    jg .Ldone

    movq 48(%rsp), %rsi       /* qm */
    movq 40(%rsp), %rdx       /* qp */
    movq 32(%rsp), %rcx       /* shock */
    movq 24(%rsp), %r8        /* hybrid */
    movq 16(%rsp), %r9        /* flux */

    /* left cell index = f-1, state from qp; right cell index = f, state from qm */
    /* qp index base: 7*((f-1)+1) = 7*f */
    /* qm index base: 7*(f+1) */
    movq %r12, %rax
    imulq $7, %rax, %r13      /* r13 = 7*f  -> qp base offset elements */
    leaq 1(%r12), %r14
    imulq $7, %r14, %r14      /* r14 = 7*(f+1) -> qm base offset elements */

    /* pointers to left state (qp + r13*8) and right state (qm + r14*8) */
    leaq (%rdx,%r13,8), %rbx  /* left state ptr (qp) */
    leaq (%rsi,%r14,8), %r15  /* right state ptr (qm) */

    /* load left: rho,u,v,w,p,gam,eint */
    movsd 0(%rbx), %xmm1      /* rhoL */
    movsd 8(%rbx), %xmm2      /* uL */
    movsd 16(%rbx), %xmm3     /* vL */
    movsd 24(%rbx), %xmm4     /* wL */
    movsd 32(%rbx), %xmm5     /* pL */
    movsd 40(%rbx), %xmm6     /* gamL */
    /* eintL not needed directly (we recompute E) */

    /* load right */
    movsd 0(%r15), %xmm7      /* rhoR */
    movsd 8(%r15), %xmm8      /* uR */
    movsd 16(%r15), %xmm9     /* vR */
    movsd 24(%r15), %xmm10    /* wR */
    movsd 32(%r15), %xmm11    /* pR */
    movsd 40(%r15), %xmm12    /* gamR */

    /* flux output pointer for this face */
    leaq (%r9,%r12,8), %r9    /* temp corrupt r9; will recompute index properly below */
    /* Actually flux index is 5*f doubles -> compute address properly */
    movq 16(%rsp), %r9
    movq %r12, %rax
    imulq $5, %rax, %rax
    leaq (%r9,%rax,8), %r9    /* r9 = &flux[5*f] */

    /* --- check tiny conditions --- */
    movsd (%rsp), %xmm15      /* tiny */
    xorpd %xmm14, %xmm14      /* zero */

    /* cond: (rho>0 && rho<tiny) for rhoL, rhoR, pL, pR -> any true => zero flux */
    xor %r11, %r11            /* flag */

    /* macro-like checks via comparisons */
    /* rhoL */
    movapd %xmm1, %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_rhoL
    comisd %xmm15, %xmm13
    jae .Lskip_rhoL
    movq $1, %r11
.Lskip_rhoL:
    movapd %xmm7, %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_rhoR
    comisd %xmm15, %xmm13
    jae .Lskip_rhoR
    movq $1, %r11
.Lskip_rhoR:
    movapd %xmm5, %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_pL
    comisd %xmm15, %xmm13
    jae .Lskip_pL
    movq $1, %r11
.Lskip_pL:
    movapd %xmm11, %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_pR
    comisd %xmm15, %xmm13
    jae .Lskip_pR
    movq $1, %r11
.Lskip_pR:

    cmpq $1, %r11
    je .Lzero_flux

    /* --- compute sound speeds ---
       csL = sqrt(gamL*pL/rhoL), csR = sqrt(gamR*pR/rhoR) */
    movsd %xmm6, %xmm13
    mulsd %xmm5, %xmm13        /* gamL*pL */
    divsd %xmm1, %xmm13        /* /rhoL */
    sqrtsd %xmm13, %xmm13      /* csL */
    /* store csL in xmm0 slot (reuse) -- we have plenty of xmm regs, use high ones */
    movsd %xmm13, %xmm0        /* csL in xmm0 (careful: tiny was xmm15 now) */

    movsd %xmm12, %xmm13
    mulsd %xmm11, %xmm13       /* gamR*pR */
    divsd %xmm7, %xmm13        /* /rhoR */
    sqrtsd %xmm13, %xmm13      /* csR */
    /* keep csR in xmm13 */

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd %xmm2, %xmm14         /* uL */
    subsd %xmm0, %xmm14         /* uL - csL */
    movsd %xmm8, %xmm15         /* uR */
    subsd %xmm13, %xmm15        /* uR - csR */
    minsd %xmm15, %xmm14        /* SL in xmm14 */

    movsd %xmm2, %xmm10_tmp_unused /* placeholder, will overwrite below properly */

    /* recompute SR using fresh temps (we reloaded vR/wR earlier into xmm9/xmm10,
       must not clobber those; use stack temporaries instead for safety) */

    /* Save needed values to stack to free registers robustly */
    sub $160, %rsp
    movsd %xmm1, 0(%rsp)    /* rhoL */
    movsd %xmm2, 8(%rsp)    /* uL */
    movsd %xmm3, 16(%rsp)   /* vL */
    movsd %xmm4, 24(%rsp)   /* wL */
    movsd %xmm5, 32(%rsp)   /* pL */
    movsd %xmm6, 40(%rsp)   /* gamL */
    movsd %xmm7, 48(%rsp)   /* rhoR */
    movsd %xmm8, 56(%rsp)   /* uR */
    movsd %xmm9, 64(%rsp)   /* vR */
    movsd %xmm10, 72(%rsp)  /* wR */
    movsd %xmm11, 80(%rsp)  /* pR */
    movsd %xmm12, 88(%rsp)  /* gamR */
    movsd %xmm0, 96(%rsp)   /* csL */
    movsd %xmm13, 104(%rsp) /* csR */
    movsd %xmm14, 112(%rsp) /* SL (partial, recompute cleanly below) */

    /* Clean recompute SL, SR from stack values */
    movsd 8(%rsp), %xmm0   /* uL */
    movsd 96(%rsp), %xmm1  /* csL */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2     /* uL-csL */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3     /* uL+csL */

    movsd 56(%rsp), %xmm4  /* uR */
    movsd 104(%rsp), %xmm5 /* csR */
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6     /* uR-csR */
    movsd %xmm4, %xmm7
    addsd %xmm5, %xmm7     /* uR+csR */

    minsd %xmm6, %xmm2     /* SL = min(uL-csL, uR-csR) */
    maxsd %xmm7, %xmm3     /* SR = max(uL+csL, uR+csR) */
    movsd %xmm2, 120(%rsp) /* SL */
    movsd %xmm3, 128(%rsp) /* SR */

    /* compute EL, ER */
    movsd 8(%rsp), %xmm0   /* uL */
    movsd 16(%rsp), %xmm1  /* vL */
    movsd 24(%rsp), %xmm2  /* wL */
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0      /* u^2+v^2+w^2 for L */
    movsd 0(%rsp), %xmm3    /* rhoL */
    mulsd %xmm3, %xmm0
    movsd $0.5, %xmm3
    mulsd %xmm3, %xmm0      /* 0.5*rho*(vel^2) */
    /* internal energy per volume for L: eint = pL/(gamL-1) */
    movsd 32(%rsp), %xmm3   /* pL */
    movsd 40(%rsp), %xmm4   /* gamL */
    movsd $1.0, %xmm5
    subsd %xmm5, %xmm4      /* gamL-1 */
    divsd %xmm4, %xmm3      /* eintL */
    addsd %xmm3, %xmm0      /* EL */
    movsd %xmm0, 136(%rsp)  /* EL */

    movsd 56(%rsp), %xmm0   /* uR */
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm0, %xmm0
    movsd 64(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0
    movsd 72(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0
    movsd 48(%rsp), %xmm3   /* rhoR */
    mulsd %xmm3, %xmm0
    movsd $0.5, %xmm3
    mulsd %xmm3, %xmm0
    movsd 80(%rsp), %xmm3   /* pR */
    movsd 88(%rsp), %xmm4   /* gamR */
    movsd $1.0, %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm3      /* eintR */
    addsd %xmm3, %xmm0      /* ER */
    movsd %xmm0, 144(%rsp)  /* ER */

    /* conserved L: rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL  -> store 152.. need more space */
    /* extend stack temp area: we'll compute fluxes directly without storing full vectors,
       by using additional stack slots appended after current 160-byte block. */
    sub $160, %rsp
    /* new block base = rsp; previous block now at rsp+160 */
    #define OLD(off) 160+off(%rsp)

    /* reload scalars */
    movsd OLD(0), %xmm0   /* rhoL */
    movsd OLD(8), %xmm1   /* uL */
    movsd OLD(16), %xmm2  /* vL */
    movsd OLD(24), %xmm3  /* wL */
    movsd OLD(32), %xmm4  /* pL */
    movsd OLD(48), %xmm5  /* rhoR */
    movsd OLD(56), %xmm6  /* uR */
    movsd OLD(64), %xmm7  /* vR */
    movsd OLD(72), %xmm8  /* wR */
    movsd OLD(80), %xmm9  /* pR */
    movsd OLD(120), %xmm10 /* SL */
    movsd OLD(128), %xmm11 /* SR */
    movsd OLD(136), %xmm12 /* EL */
    movsd OLD(144), %xmm13 /* ER */

    /* conserved L components */
    movsd %xmm0, 0(%rsp)      /* UL0 = rhoL */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)      /* UL1 = rhoL*uL  (xmm1 now rhoL*uL) */
    movsd OLD(0), %xmm1       /* reload rhoL */
    movsd OLD(16), %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 16(%rsp)    /* UL2 = rhoL*vL */
    movsd OLD(24), %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 24(%rsp)    /* UL3 = rhoL*wL */
    movsd %xmm12, 32(%rsp)    /* UL4 = EL */

    /* conserved R */
    movsd OLD(48), %xmm1      /* rhoR */
    movsd %xmm1, 40(%rsp)     /* UR0 */
    movsd OLD(56), %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 48(%rsp)    /* UR1 = rhoR*uR */
    movsd OLD(64), %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 56(%rsp)    /* UR2 */
    movsd OLD(72), %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 64(%rsp)    /* UR3 */
    movsd %xmm13, 72(%rsp)    /* UR4 = ER */

    /* physical flux L: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd OLD(0), %xmm0   /* rhoL */
    movsd OLD(8), %xmm1   /* uL */
    movsd OLD(16), %xmm2  /* vL */
    movsd OLD(24), %xmm3  /* wL */
    movsd OLD(32), %xmm4  /* pL */
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5       /* rhoL*uL */
    movsd %xmm5, 80(%rsp)    /* FL0 */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6       /* rhoL*uL*uL */
    addsd %xmm4, %xmm6       /* + pL */
    movsd %xmm6, 88(%rsp)    /* FL1 */
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6       /* rhoL*uL*vL */
    movsd %xmm6, 96(%rsp)    /* FL2 */
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6       /* rhoL*uL*wL */
    movsd %xmm6, 104(%rsp)   /* FL3 */
    movsd %xmm12, %xmm6      /* EL */
    addsd %xmm4, %xmm6       /* EL+pL */
    mulsd %xmm1, %xmm6       /* (EL+pL)*uL */
    movsd %xmm6, 112(%rsp)   /* FL4 */

    /* physical flux R */
    movsd OLD(48), %xmm0  /* rhoR */
    movsd OLD(56), %xmm1  /* uR */
    movsd OLD(64), %xmm2  /* vR */
    movsd OLD(72), %xmm3  /* wR */
    movsd OLD(80), %xmm4  /* pR */
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5      /* rhoR*uR */
    movsd %xmm5, 120(%rsp)  /* FR0 */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 128(%rsp)  /* FR1 */
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 136(%rsp)  /* FR2 */
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 144(%rsp)  /* FR3 */
    movsd %xmm13, %xmm6     /* ER */
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 152(%rsp)  /* FR4 */

    /* Now decide HLLE vs HLLC.
       hybrid flag check: shock[f-1+1]=shock[f], shock[f+1] */
    movq 24+320(%rsp), %r8    /* hybrid: offset = original stack (160+160=320) +24 */
    /* Note: stack has grown by 160+160=320 since we pushed hybrid at [rsp+24] originally
       at that time rsp pointed to the base before these subs. Let's recompute offset:
       Original base (right after our initial pushes+sub16) had hybrid at [rsp+24].
       We then did: sub 160 (block1), sub 160 (block2) => total extra 320.
       So now hybrid is at [rsp+320+24] = [rsp+344]. */
    movq 344(%rsp), %r8
    movq 352(%rsp), %rcx   /* shock pointer: originally at [rsp+32], now +320 => 352 */

    testq %r8, %r8
    jz .Lhllc

    /* check shock[f] (cell f-1) and shock[f+1] (cell f) */
    movq %r12, %rax           /* f */
    movq (%rcx,%rax,8), %r14  /* shock[f]  == shock flag for cell f-1 */
    leaq 1(%r12), %rax
    movq (%rcx,%rax,8), %r15  /* shock[f+1] == shock flag for cell f */
    orq %r15, %r14
    testq %r14, %r14
    jz .Lhllc

    /* ---- HLLE branch ---- */
    movsd OLD(120), %xmm10  /* SL */
    movsd OLD(128), %xmm11  /* SR */
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm10    /* SL vs 0 */
    ja .Lhlle_left           /* SL > 0 */
    comisd %xmm9, %xmm11    /* SR vs 0 */
    jb .Lhlle_right          /* SR < 0 */

    /* middle case: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd %xmm11, %xmm12     /* SR */
    movsd %xmm10, %xmm13     /* SL */
    movsd %xmm12, %xmm14
    subsd %xmm13, %xmm14     /* SR - SL */
    movsd %xmm14, 160(%rsp)  /* denom, store beyond block (safe scratch) -- but block is 160 bytes sized [0..159]; need extra scratch */
    /* We'll just keep denom in a register-safe xmm by recomputing each time instead of storing far. */
    movq %r9, %rbx           /* save flux ptr */
    xorq %r13, %r13          /* component index */
.Lhlle_mid_loop:
    movsd 80(%rsp,%r13,8), %xmm0   /* FL[i] */
    movsd 120(%rsp,%r13,8), %xmm1  /* FR[i] */
    movsd 0(%rsp,%r13,8), %xmm2    /* UL[i] */
    movsd 40(%rsp,%r13,8), %xmm3   /* UR[i] */
    mulsd %xmm12, %xmm0            /* SR*FL */
    mulsd %xmm13, %xmm1            /* SL*FR */
    subsd %xmm1, %xmm0             /* SR*FL - SL*FR */
    subsd %xmm2, %xmm3              /* UR-UL */
    mulsd %xmm12, %xmm3
    mulsd %xmm13, %xmm3             /* SR*SL*(UR-UL) */
    addsd %xmm3, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, (%rbx,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_mid_loop
    jmp .Lface_done

.Lhlle_left:
    movq %r9, %rbx
    xorq %r13, %r13
.Lhlle_left_copy:
    movsd 80(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%rbx,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_left_copy
    jmp .Lface_done

.Lhlle_right:
    movq %r9, %rbx
    xorq %r13, %r13
.Lhlle_right_copy:
    movsd 120(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%rbx,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_right_copy
    jmp .Lface_done

.Lhllc:
    movsd OLD(120), %xmm10  /* SL */
    movsd OLD(128), %xmm11  /* SR */
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm10
    jae .Lhllc_left   /* SL >= 0 */

    /* compute qs and ps */
    movsd OLD(48), %xmm0   /* rhoR */
    movsd OLD(56), %xmm1   /* uR */
    movsd %xmm11, %xmm2    /* SR */
    subsd %xmm1, %xmm2     /* SR-uR */
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3     /* rhoR*uR */
    mulsd %xmm2, %xmm3     /* rhoR*uR*(SR-uR) */

    movsd OLD(0), %xmm4    /* rhoL */
    movsd OLD(8), %xmm5    /* uL */
    movsd %xmm10, %xmm6    /* SL */
    subsd %xmm5, %xmm6     /* SL-uL */
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7     /* rhoL*uL*(SL-uL) */

    subsd %xmm7, %xmm3     /* rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) */
    movsd OLD(32), %xmm8   /* pL */
    movsd OLD(80), %xmm12  /* pR */
    addsd %xmm8, %xmm3
    subsd %xmm12, %xmm3    /* numerator */

    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13    /* rhoR*(SR-uR) */
    movsd %xmm4, %xmm14
    mulsd %xmm6, %xmm14    /* rhoL*(SL-uL) */
    subsd %xmm14, %xmm13   /* denom */

    movsd %xmm3, %xmm15
    divsd %xmm13, %xmm15   /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd %xmm15, %xmm0
    subsd %xmm5, %xmm0     /* qs-uL */
    mulsd %xmm14, %xmm0    /* rhoL*(SL-uL)*(qs-uL) */
    addsd %xmm8, %xmm0     /* ps */

    /* decide branch based on qs */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    jae .Lhllc_star_left   /* qs >= 0 -> left star, S = SL */

    /* qs < 0 */
    comisd %xmm1, %xmm11   /* SR vs 0 */
    jb .Lhllc_right2       /* SR < 0 -> right physical flux */
    /* else right star, S = SR */
    jmp .Lhllc_star_right

.Lhllc_left:
    movq %r9, %rbx
    xorq %r13, %r13
.Lhllc_left_copy:
    movsd 80(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%rbx,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhllc_left_copy
    jmp .Lface_done

.Lhllc_right2:
    movq %r9, %rbx
    xorq %r13, %r13
.Lhllc_right2_copy:
    movsd 120(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%rbx,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhllc_right2_copy
    jmp .Lface_done

.Lhllc_star_left:
    /* side = L; S = SL; qs, ps already in xmm15, xmm0 */
    movsd %xmm15, 160+16(%rsp)   /* reuse scratch beyond our 160 block? need fresh scratch area */
    /* Use a dedicated extra scratch block to avoid clobbering OLD(.) region */
    sub $48, %rsp
    movsd %xmm15, 0(%rsp)   /* qs */
    movsd %xmm0, 8(%rsp)    /* ps */
    movsd %xmm10, 16(%rsp)  /* S = SL */

    movsd OLD(8+48), %xmm1  /* u (uL) ; OLD macro offset base shifts by +48 now */
    /* recompute offsets manually since OLD macro fixed at 160; now total extra 48 */
    movsd 160+48+0(%rsp), %xmm2   /* rho (rhoL) */
    movsd 160+48+8(%rsp), %xmm1   /* u */
    movsd 160+48+16(%rsp), %xmm3  /* v */
    movsd 160+48+24(%rsp), %xmm4  /* w */
    movsd 160+48+32(%rsp), %xmm5  /* p */
    movsd 136+48(%rsp), %xmm6     /* E (EL) */

    movsd 16(%rsp), %xmm7   /* S */
    movsd 0(%rsp), %xmm8    /* qs */
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9      /* S-u */
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10     /* S-qs */
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11    /* r = (S-u)/(S-qs) */

    /* star state */
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12     /* rho*r  -> star0 */
    movsd %xmm12, %xmm13
    mulsd %xmm8, %xmm13      /* rho*r*qs -> star1 */
    movsd %xmm2, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm11, %xmm14     /* rho*v*r -> star2 */
    movsd %xmm2, %xmm15
    mulsd %xmm4, %xmm15
    mulsd %xmm11, %xmm15     /* rho*w*r -> star3 */

    /* star4 = E*r + (ps*qs - p*u)/(S-qs) */
    movsd 8(%rsp), %xmm0     /* ps */
    mulsd %xmm8, %xmm0       /* ps*qs */
    movsd %xmm5, %xmm1
    movsd 160+48+8(%rsp), %xmm9  /* reload u */
    mulsd %xmm9, %xmm1       /* p*u */
    subsd %xmm1, %xmm0       /* ps*qs - p*u */
    divsd %xmm10, %xmm0      /* /(S-qs) */
    movsd %xmm6, %xmm1
    mulsd %xmm11, %xmm1      /* E*r */
    addsd %xmm1, %xmm0       /* star4 */

    /* flux = F_left + S*(star - U_left) */
    movq %r9, %rbx
    /* F components at 80.. (now +48 offset) ; U components at 0.. (+48 offset) */
    movsd 80+48(%rsp), %xmm1
    subsd 0+48(%rsp), %xmm12 /* star0 - UL0 */
    mulsd 16(%rsp), %xmm12   /* *S */
    addsd %xmm1, %xmm12
    movsd %xmm12, (%rbx)

    movsd 88+48(%rsp), %xmm1
    subsd 8+48(%rsp), %xmm13
    mulsd 16(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 8(%rbx)

    movsd 96+48(%rsp), %xmm1
    subsd 16+48(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm14, 16(%rbx)

    movsd 104+48(%rsp), %xmm1
    subsd 24+48(%rsp), %xmm15
    mulsd 16(%rsp), %xmm15
    addsd %xmm1, %xmm15
    movsd %xmm15, 24(%rbx)

    movsd 112+48(%rsp), %xmm1
    subsd 32+48(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx)

    add $48, %rsp
    jmp .Lface_done

.Lhllc_star_right:
    /* side = R; S = SR */
    sub $48, %rsp
    movsd %xmm15, 0(%rsp)   /* qs */
    movsd %xmm0, 8(%rsp)    /* ps */
    movsd %xmm11, 16(%rsp)  /* S = SR */

    movsd 160+48+48(%rsp), %xmm2   /* rhoR */
    movsd 160+48+56(%rsp), %xmm1   /* uR */
    movsd 160+48+64(%rsp), %xmm3   /* vR */
    movsd 160+48+72(%rsp), %xmm4   /* wR */
    movsd 160+48+80(%rsp), %xmm5   /* pR */
    movsd 144+48(%rsp), %xmm6      /* ER */

    movsd 16(%rsp), %xmm7   /* S */
    movsd 0(%rsp), %xmm8    /* qs */
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9      /* S-u */
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10     /* S-qs */
    movsd %xmm9, %xmm11b_unused
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11    /* r */

    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12     /* star0 */
    movsd %xmm12, %xmm13
    mulsd %xmm8, %xmm13      /* star1 */
    movsd %xmm2, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm11, %xmm14     /* star2 */
    movsd %xmm2, %xmm15
    mulsd %xmm4, %xmm15
    mulsd %xmm11, %xmm15     /* star3 */

    movsd 8(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm5, %xmm1
    movsd 160+48+56(%rsp), %xmm9
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0       /* star4 */

    movq %r9, %rbx
    movsd 120+48(%rsp), %xmm1
    subsd 40+48(%rsp), %xmm12
    mulsd 16(%rsp), %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, (%rbx)

    movsd 128+48(%rsp), %xmm1
    subsd 48+48(%rsp), %xmm13
    mulsd 16(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 8(%rbx)

    movsd 136+48(%rsp), %xmm1
    subsd 56+48(%rsp), %xmm14
    mulsd 16(%rsp), %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm14, 16(%rbx)

    movsd 144+48(%rsp), %xmm1
    subsd 64+48(%rsp), %xmm15
    mulsd 16(%rsp), %xmm15
    addsd %xmm1, %xmm15
    movsd %xmm15, 24(%rbx)

    movsd 152+48(%rsp), %xmm1
    subsd 72+48(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx)

    add $48, %rsp
    jmp .Lface_done

.Lface_done:
    add $320, %rsp   /* pop both 160-byte blocks */
    jmp .Lnext

.Lzero_flux:
    movq 16(%rsp), %r9
    movq %r12, %rax
    imulq $5, %rax, %rax
    leaq (%r9,%rax,8), %r9
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)

.Lnext:
    incq %r12
    jmp .Lloop

.Ldone:
    add $16, %rsp
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_riemann, .-spark_riemann
