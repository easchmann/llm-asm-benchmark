/* spark_riemann: HLLC/HLLE Riemann fluxes for all faces 0..n
 *
 * Args (SysV AMD64):
 *   %rdi = n, %rsi = qm, %rdx = qp, %rcx = shock,
 *   %r8  = hybrid, %xmm0 = tiny, %r9 = flux
 *
 * Stack frame scratch layout (offsets from %rsp):
 *    0 cL      8 cR      16 EL     24 ER
 *   32 SL     40 SR      48 qs     56 ps
 *   64 UL[0]  72 UL[1]  80 UL[2]  88 UL[3]  96 UL[4]
 *  104 UR[0] 112 UR[1] 120 UR[2] 128 UR[3] 136 UR[4]
 *  144 FL[0] 152 FL[1] 160 FL[2] 168 FL[3] 176 FL[4]
 *  184 FR[0] 192 FR[1] 200 FR[2] 208 FR[3] 216 FR[4]
 *  224 tiny
 */

    .text
    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    subq  $240, %rsp
    movsd %xmm0, 224(%rsp)          /* save tiny */

    movq  %rdx, %r10                /* qp cursor: right state of cell f-1 = qp[7f..] */
    leaq  56(%rsi), %r11            /* qm cursor: left state of cell f  = qm[7(f+1)..] */
    xorl  %eax, %eax                /* f = 0 */

.Lloop:
    leaq  (%rax,%rax,4), %rsi
    leaq  (%r9,%rsi,8), %rsi        /* rsi = flux + 40*f */

    /* ---- load left state (qp right-face of cell f-1) ---- */
    movsd  0(%r10), %xmm1           /* rhoL */
    movsd  8(%r10), %xmm2           /* uL   */
    movsd 16(%r10), %xmm3           /* vL   */
    movsd 24(%r10), %xmm4           /* wL   */
    movsd 32(%r10), %xmm5           /* pL   */
    movsd 40(%r10), %xmm6           /* gL   */
    movsd 48(%r10), %xmm7           /* eL   */
    /* ---- load right state (qm left-face of cell f) ---- */
    movsd  0(%r11), %xmm8           /* rhoR */
    movsd  8(%r11), %xmm9           /* uR   */
    movsd 16(%r11), %xmm10          /* vR   */
    movsd 24(%r11), %xmm11          /* wR   */
    movsd 32(%r11), %xmm12          /* pR   */
    movsd 40(%r11), %xmm13          /* gR   */
    movsd 48(%r11), %xmm14          /* eR   */

    /* ---- zero flux if 0 < x < tiny for rhoL,rhoR,pL,pR ---- */
    movsd 224(%rsp), %xmm0          /* tiny */
    xorpd %xmm15, %xmm15            /* 0.0  */
    comisd %xmm0, %xmm1
    jae 1f
    comisd %xmm15, %xmm1
    ja  .Lzero
1:
    comisd %xmm0, %xmm8
    jae 2f
    comisd %xmm15, %xmm8
    ja  .Lzero
2:
    comisd %xmm0, %xmm5
    jae 3f
    comisd %xmm15, %xmm5
    ja  .Lzero
3:
    comisd %xmm0, %xmm12
    jae 4f
    comisd %xmm15, %xmm12
    ja  .Lzero
4:

    /* ---- sound speeds c = sqrt(gamma*p/rho) ---- */
    mulsd %xmm5, %xmm6
    divsd %xmm1, %xmm6
    sqrtsd %xmm6, %xmm6             /* cL */
    movsd %xmm6, 0(%rsp)
    mulsd %xmm12, %xmm13
    divsd %xmm8, %xmm13
    sqrtsd %xmm13, %xmm13           /* cR */
    movsd %xmm13, 8(%rsp)

    /* ---- total energies E = 0.5*rho*(u^2+v^2+w^2) + e ---- */
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm3, %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm15             /* uL^2+vL^2+wL^2 */
    mulsd %xmm1, %xmm15
    mulsd .LC_half(%rip), %xmm15
    addsd %xmm15, %xmm7             /* EL */
    movsd %xmm7, 16(%rsp)
    movsd %xmm7, 96(%rsp)           /* UL[4] */

    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm10, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    mulsd .LC_half(%rip), %xmm15
    addsd %xmm15, %xmm14            /* ER */
    movsd %xmm14, 24(%rsp)
    movsd %xmm14, 136(%rsp)         /* UR[4] */

    /* ---- conserved vectors ---- */
    movsd %xmm1, 64(%rsp)           /* UL[0] = rhoL */
    movsd %xmm8, 104(%rsp)          /* UR[0] = rhoR */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15             /* rhoL*uL */
    movsd %xmm15, 72(%rsp)          /* UL[1] */
    movsd %xmm15, 144(%rsp)         /* FL[0] */
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15             /* rhoL*vL */
    movsd %xmm15, 80(%rsp)          /* UL[2] */
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15             /* rhoL*wL */
    movsd %xmm15, 88(%rsp)          /* UL[3] */
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15             /* rhoR*uR */
    movsd %xmm15, 112(%rsp)         /* UR[1] */
    movsd %xmm15, 184(%rsp)         /* FR[0] */
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15            /* rhoR*vR */
    movsd %xmm15, 120(%rsp)         /* UR[2] */
    movsd %xmm8, %xmm15
    mulsd %xmm11, %xmm15            /* rhoR*wR */
    movsd %xmm15, 128(%rsp)         /* UR[3] */

    /* ---- physical fluxes ---- */
    movsd 144(%rsp), %xmm15         /* rhoL*uL */
    movsd %xmm15, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0              /* rhoL*uL*uL + pL */
    movsd %xmm0, 152(%rsp)          /* FL[1] */
    movsd %xmm15, %xmm0
    mulsd %xmm3, %xmm0              /* rhoL*uL*vL */
    movsd %xmm0, 160(%rsp)          /* FL[2] */
    movsd %xmm15, %xmm0
    mulsd %xmm4, %xmm0              /* rhoL*uL*wL */
    movsd %xmm0, 168(%rsp)          /* FL[3] */
    movsd %xmm7, %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0              /* (EL+pL)*uL */
    movsd %xmm0, 176(%rsp)          /* FL[4] */

    movsd 184(%rsp), %xmm15         /* rhoR*uR */
    movsd %xmm15, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0             /* rhoR*uR*uR + pR */
    movsd %xmm0, 192(%rsp)          /* FR[1] */
    movsd %xmm15, %xmm0
    mulsd %xmm10, %xmm0             /* rhoR*uR*vR */
    movsd %xmm0, 200(%rsp)          /* FR[2] */
    movsd %xmm15, %xmm0
    mulsd %xmm11, %xmm0             /* rhoR*uR*wR */
    movsd %xmm0, 208(%rsp)          /* FR[3] */
    movsd %xmm14, %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0              /* (ER+pR)*uR */
    movsd %xmm0, 216(%rsp)          /* FR[4] */

    /* ---- Davis wave speeds ---- */
    movsd %xmm2, %xmm15
    subsd %xmm6, %xmm15             /* uL - cL */
    movsd %xmm9, %xmm0
    subsd %xmm13, %xmm0             /* uR - cR */
    minsd %xmm0, %xmm15             /* SL */
    movsd %xmm15, 32(%rsp)
    movsd %xmm2, %xmm15
    addsd %xmm6, %xmm15             /* uL + cL */
    movsd %xmm9, %xmm0
    addsd %xmm13, %xmm0             /* uR + cR */
    maxsd %xmm0, %xmm15             /* SR */
    movsd %xmm15, 40(%rsp)

    /* ---- solver selection ---- */
    testq %r8, %r8
    je    .Lhllc                    /* hybrid == 0 -> HLLC */
    movq  0(%rcx,%rax,8), %rdx      /* shock[f]   (cell f-1) */
    orq   8(%rcx,%rax,8), %rdx      /* shock[f+1] (cell f)   */
    je    .Lhllc                    /* no shock -> HLLC */

/* ============ HLLE ============ */
.Lhlle:
    movsd 32(%rsp), %xmm13          /* SL */
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm13
    ja    .Lcopy_FL                 /* SL > 0 */
    movsd 40(%rsp), %xmm15          /* SR */
    comisd %xmm6, %xmm15
    jb    .Lcopy_FR                 /* SR < 0 */
    movsd %xmm15, %xmm14
    subsd %xmm13, %xmm14            /* SR - SL */
    movsd %xmm15, %xmm5
    mulsd %xmm13, %xmm5             /* SR*SL */
    xorl  %edx, %edx
.Lhlle_mix:
    movsd 144(%rsp,%rdx), %xmm0     /* FL[i] */
    mulsd %xmm15, %xmm0             /* SR*FL[i] */
    movsd 184(%rsp,%rdx), %xmm1     /* FR[i] */
    mulsd %xmm13, %xmm1             /* SL*FR[i] */
    subsd %xmm1, %xmm0
    movsd 104(%rsp,%rdx), %xmm1     /* UR[i] */
    subsd 64(%rsp,%rdx), %xmm1      /* UR[i]-UL[i] */
    mulsd %xmm5, %xmm1              /* SR*SL*(UR-UL) */
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 0(%rsi,%rdx)
    addq  $8, %rdx
    cmpq  $40, %rdx
    jb    .Lhlle_mix
    jmp   .Lnext

/* ============ HLLC ============ */
.Lhllc:
    xorpd %xmm6, %xmm6
    movsd 32(%rsp), %xmm15          /* SL */
    comisd %xmm6, %xmm15
    jae   .Lcopy_FL                 /* SL >= 0 */
    /* contact speed qs */
    movsd 40(%rsp), %xmm3
    subsd %xmm9, %xmm3              /* a = SR - uR */
    movsd %xmm15, %xmm4
    subsd %xmm2, %xmm4              /* b = SL - uL */
    movsd 112(%rsp), %xmm13         /* rhoR*uR */
    mulsd %xmm3, %xmm13             /* rhoR*uR*a */
    movsd 72(%rsp), %xmm14          /* rhoL*uL */
    mulsd %xmm4, %xmm14             /* rhoL*uL*b */
    subsd %xmm14, %xmm13
    addsd %xmm5, %xmm13
    subsd %xmm12, %xmm13            /* numerator */
    movsd %xmm8, %xmm14
    mulsd %xmm3, %xmm14             /* rhoR*a */
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15             /* rhoL*b */
    subsd %xmm15, %xmm14            /* denominator */
    divsd %xmm14, %xmm13            /* qs */
    movsd %xmm13, 48(%rsp)
    /* contact pressure ps = rhoL*b*(qs-uL) + pL */
    movsd %xmm13, %xmm14
    subsd %xmm2, %xmm14
    mulsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, 56(%rsp)
    /* side selection */
    comisd %xmm6, %xmm13
    jae   .Lhllc_left               /* qs >= 0 : left star, S = SL */
    movsd 40(%rsp), %xmm15          /* SR */
    comisd %xmm6, %xmm15
    jae   .Lhllc_right              /* SR >= 0 : right star, S = SR */
    jmp   .Lcopy_FR                 /* SR < 0 */

.Lhllc_left:
    movsd 32(%rsp), %xmm15          /* S = SL */
    movsd 48(%rsp), %xmm13          /* qs */
    movsd %xmm15, %xmm3
    subsd %xmm2, %xmm3              /* S - uL */
    movsd %xmm15, %xmm4
    subsd %xmm13, %xmm4             /* S - qs */
    divsd %xmm4, %xmm3              /* r = (S-u)/(S-qs) */
    /* component 0: rhoL*r */
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    subsd 64(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 144(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    /* component 1: rhoL*r*qs */
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    mulsd %xmm13, %xmm0
    subsd 72(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    /* component 2: (rhoL*vL)*r */
    movsd 80(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    subsd 80(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 160(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    /* component 3: (rhoL*wL)*r */
    movsd 88(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    subsd 88(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    /* component 4: EL*r + (ps*qs - pL*uL)/(S-qs) */
    movsd 56(%rsp), %xmm0           /* ps */
    mulsd %xmm13, %xmm0             /* ps*qs */
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6              /* pL*uL */
    subsd %xmm6, %xmm0
    divsd %xmm4, %xmm0
    movsd 16(%rsp), %xmm6           /* EL */
    mulsd %xmm3, %xmm6              /* EL*r */
    addsd %xmm6, %xmm0
    subsd 96(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 176(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp   .Lnext

.Lhllc_right:
    movsd 40(%rsp), %xmm15          /* S = SR */
    movsd 48(%rsp), %xmm13          /* qs */
    movsd %xmm15, %xmm3
    subsd %xmm9, %xmm3              /* S - uR */
    movsd %xmm15, %xmm4
    subsd %xmm13, %xmm4             /* S - qs */
    divsd %xmm4, %xmm3              /* r */
    movsd %xmm8, %xmm0
    mulsd %xmm3, %xmm0
    subsd 104(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd %xmm8, %xmm0
    mulsd %xmm3, %xmm0
    mulsd %xmm13, %xmm0
    subsd 112(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 192(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 120(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    subsd 120(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 200(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 128(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    subsd 128(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 208(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 56(%rsp), %xmm0           /* ps */
    mulsd %xmm13, %xmm0             /* ps*qs */
    movsd %xmm12, %xmm6
    mulsd %xmm9, %xmm6              /* pR*uR */
    subsd %xmm6, %xmm0
    divsd %xmm4, %xmm0
    movsd 24(%rsp), %xmm6           /* ER */
    mulsd %xmm3, %xmm6              /* ER*r */
    addsd %xmm6, %xmm0
    subsd 136(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 216(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp   .Lnext

/* ============ common output paths ============ */
.Lcopy_FL:
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp   .Lnext

.Lcopy_FR:
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp   .Lnext

.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    movsd %xmm0, 8(%rsi)
    movsd %xmm0, 16(%rsi)
    movsd %xmm0, 24(%rsi)
    movsd %xmm0, 32(%rsi)

.Lnext:
    addq  $56, %r10
    addq  $56, %r11
    incq  %rax
    cmpq  %rdi, %rax
    jle   .Lloop                    /* f <= n */

    addq  $240, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
