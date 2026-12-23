/* spark_riemann - HLLC (with hybrid HLLE) fluxes for faces 0..n.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 *
 * SysV:  rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *        r8 = hybrid, xmm0 = tiny, r9 = flux
 *
 * State of cell i, left face : qm[7*(i+1)+v]
 * State of cell i, right face: qp[7*(i+1)+v]
 * Face f: left state  = qp[7*f   + v]   (right face of cell f-1)
 *         right state = qm[7*f+7 + v]   (left  face of cell f)
 *
 * Stack frame per face (two 128-byte blocks, left at 0, right at 128):
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 E,
 *   +48 U0, +56 U1, +64 U2, +72 U3, +80 U4   (conserved)
 *   +88 F0, +96 F1, +104 F2, +112 F3, +120 F4 (physical flux)
 */

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

spark_riemann:
    sub     $256, %rsp
    add     $56, %rsi           /* qm cursor: left face of cell f at qm[7*(f+1)] */
    xor     %eax, %eax          /* f = 0 */

    .p2align 4
.Lface_loop:
    /* ---- load left state (from qp) ---- */
    movsd   (%rdx), %xmm1       /* rhoL */
    movsd   8(%rdx), %xmm2      /* uL   */
    movsd   16(%rdx), %xmm3     /* vL   */
    movsd   24(%rdx), %xmm4     /* wL   */
    movsd   32(%rdx), %xmm5     /* pL   */
    movsd   40(%rdx), %xmm6     /* gL   */
    movsd   48(%rdx), %xmm7     /* ieL  */
    /* ---- load right state (from qm) ---- */
    movsd   (%rsi), %xmm8       /* rhoR */
    movsd   8(%rsi), %xmm9      /* uR   */
    movsd   16(%rsi), %xmm10    /* vR   */
    movsd   24(%rsi), %xmm11    /* wR   */
    movsd   32(%rsi), %xmm12    /* pR   */
    movsd   40(%rsi), %xmm13    /* gR   */
    movsd   48(%rsi), %xmm14    /* ieR  */

    /* ---- if any of rhoL,pL,rhoR,pR < tiny: zero flux ---- */
    movapd  %xmm1, %xmm15
    minsd   %xmm5, %xmm15
    minsd   %xmm8, %xmm15
    minsd   %xmm12, %xmm15      /* min of the four */
    comisd  %xmm15, %xmm0       /* tiny > min ? */
    ja      .Lzero

    /* ---- store left primitives ---- */
    movsd   %xmm1, 0(%rsp)
    movsd   %xmm1, 48(%rsp)     /* U0 = rho */
    movsd   %xmm2, 8(%rsp)
    movsd   %xmm3, 16(%rsp)
    movsd   %xmm4, 24(%rsp)
    movsd   %xmm5, 32(%rsp)

    /* aL = sqrt(gammaL*pL/rhoL) */
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm6

    /* EL = 0.5*rhoL*(u^2+v^2+w^2) + ieL */
    mulsd   %xmm3, %xmm3        /* v^2 */
    mulsd   %xmm4, %xmm4        /* w^2 */
    movapd  %xmm2, %xmm15
    mulsd   %xmm2, %xmm15       /* u^2 */
    addsd   %xmm3, %xmm15
    addsd   %xmm4, %xmm15       /* ke */
    movapd  %xmm1, %xmm3
    mulsd   .LChalf(%rip), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   %xmm7, %xmm3        /* EL */
    movsd   %xmm3, 40(%rsp)
    movsd   %xmm3, 80(%rsp)     /* U4 = E */

    /* left momenta and physical flux */
    movapd  %xmm1, %xmm4
    mulsd   %xmm2, %xmm4        /* mxL = rhoL*uL */
    movsd   %xmm4, 56(%rsp)     /* U1 */
    movsd   %xmm4, 88(%rsp)     /* F0 = rho*u */
    movapd  %xmm4, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm5, %xmm15
    movsd   %xmm15, 96(%rsp)    /* F1 = rho*u*u + p */
    movapd  %xmm4, %xmm15
    mulsd   16(%rsp), %xmm15
    movsd   %xmm15, 104(%rsp)   /* F2 = rho*u*v */
    movapd  %xmm4, %xmm15
    mulsd   24(%rsp), %xmm15
    movsd   %xmm15, 112(%rsp)   /* F3 = rho*u*w */
    movapd  %xmm3, %xmm15
    addsd   %xmm5, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 120(%rsp)   /* F4 = (E+p)*u */
    movapd  %xmm1, %xmm15
    mulsd   16(%rsp), %xmm15
    movsd   %xmm15, 64(%rsp)    /* U2 = rho*v */
    movapd  %xmm1, %xmm15
    mulsd   24(%rsp), %xmm15
    movsd   %xmm15, 72(%rsp)    /* U3 = rho*w */

    /* left wave-speed estimates */
    movapd  %xmm2, %xmm15
    subsd   %xmm6, %xmm15       /* uL - aL */
    movapd  %xmm2, %xmm7
    addsd   %xmm6, %xmm7        /* uL + aL */

    /* ---- store right primitives ---- */
    movsd   %xmm8, 128(%rsp)
    movsd   %xmm8, 176(%rsp)    /* UR0 */
    movsd   %xmm9, 136(%rsp)
    movsd   %xmm10, 144(%rsp)
    movsd   %xmm11, 152(%rsp)
    movsd   %xmm12, 160(%rsp)

    /* aR = sqrt(gammaR*pR/rhoR) */
    mulsd   %xmm12, %xmm13
    divsd   %xmm8, %xmm13
    sqrtsd  %xmm13, %xmm13

    /* ER = 0.5*rhoR*(u^2+v^2+w^2) + ieR */
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    movapd  %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm10, %xmm1
    addsd   %xmm11, %xmm1
    movapd  %xmm8, %xmm2
    mulsd   .LChalf(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm14, %xmm2       /* ER */
    movsd   %xmm2, 168(%rsp)
    movsd   %xmm2, 208(%rsp)    /* UR4 */

    /* right momenta and physical flux */
    movapd  %xmm8, %xmm3
    mulsd   %xmm9, %xmm3        /* mxR */
    movsd   %xmm3, 184(%rsp)    /* UR1 */
    movsd   %xmm3, 216(%rsp)    /* FR0 */
    movapd  %xmm3, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm12, %xmm1
    movsd   %xmm1, 224(%rsp)    /* FR1 */
    movapd  %xmm3, %xmm1
    mulsd   144(%rsp), %xmm1
    movsd   %xmm1, 232(%rsp)    /* FR2 */
    movapd  %xmm3, %xmm1
    mulsd   152(%rsp), %xmm1
    movsd   %xmm1, 240(%rsp)    /* FR3 */
    movapd  %xmm2, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, 248(%rsp)    /* FR4 */
    movapd  %xmm8, %xmm1
    mulsd   144(%rsp), %xmm1
    movsd   %xmm1, 192(%rsp)    /* UR2 */
    movapd  %xmm8, %xmm1
    mulsd   152(%rsp), %xmm1
    movsd   %xmm1, 200(%rsp)    /* UR3 */

    /* right wave-speed estimates, combine (Davis) */
    movapd  %xmm9, %xmm1
    subsd   %xmm13, %xmm1       /* uR - aR */
    movapd  %xmm9, %xmm4
    addsd   %xmm13, %xmm4       /* uR + aR */
    minsd   %xmm1, %xmm15       /* SL */
    maxsd   %xmm4, %xmm7        /* SR */

    /* ---- choose HLLE or HLLC ---- */
    test    %r8, %r8
    je      .Lhllc
    mov     (%rcx), %r10        /* shock[f]   (cell f-1) */
    or      8(%rcx), %r10       /* shock[f+1] (cell f)   */
    jne     .Lhlle

    /* ================= HLLC ================= */
.Lhllc:
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm15       /* SL vs 0 */
    jae     .LcopyL             /* SL >= 0 -> left physical flux */

    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
            / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movapd  %xmm15, %xmm1
    subsd   8(%rsp), %xmm1      /* dL = SL - uL */
    movapd  %xmm7, %xmm2
    subsd   136(%rsp), %xmm2    /* dR = SR - uR */
    movsd   184(%rsp), %xmm3    /* rhoR*uR */
    mulsd   %xmm2, %xmm3
    movsd   56(%rsp), %xmm4     /* rhoL*uL */
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm3
    addsd   32(%rsp), %xmm3     /* + pL */
    subsd   160(%rsp), %xmm3    /* - pR */
    movsd   128(%rsp), %xmm4    /* rhoR */
    mulsd   %xmm2, %xmm4
    movsd   0(%rsp), %xmm5      /* rhoL */
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm3        /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   0(%rsp), %xmm4
    mulsd   %xmm1, %xmm4        /* rhoL*(SL-uL) */
    movapd  %xmm3, %xmm5
    subsd   8(%rsp), %xmm5      /* qs-uL */
    mulsd   %xmm5, %xmm4
    addsd   32(%rsp), %xmm4     /* ps */

    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm3        /* qs vs 0 */
    jae     .Lstar_left         /* qs >= 0 -> left star, S = SL */
    comisd  %xmm5, %xmm7        /* SR vs 0 */
    jae     .Lstar_right        /* qs < 0, SR >= 0 -> right star, S = SR */
    jmp     .LcopyR             /* SR < 0 -> right physical flux */

.Lstar_left:
    xor     %r10d, %r10d        /* left block at rsp+0 */
    movapd  %xmm15, %xmm6       /* S = SL */
    jmp     .Lstar_common
.Lstar_right:
    mov     $128, %r10d         /* right block at rsp+128 */
    movapd  %xmm7, %xmm6        /* S = SR */

    /* xmm3 = qs, xmm4 = ps, xmm6 = S, r10 = side block offset */
.Lstar_common:
    movapd  %xmm6, %xmm5
    subsd   %xmm3, %xmm5        /* S - qs */
    movapd  %xmm6, %xmm1
    subsd   8(%rsp,%r10), %xmm1 /* S - u */
    divsd   %xmm5, %xmm1        /* r = (S-u)/(S-qs) */

    /* flux0 = F0 + S*(rho*r - U0) */
    movsd   (%rsp,%r10), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   48(%rsp,%r10), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   88(%rsp,%r10), %xmm2
    movsd   %xmm2, (%r9)

    /* flux1 = F1 + S*(rho*r*qs - U1) */
    movsd   (%rsp,%r10), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2
    subsd   56(%rsp,%r10), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   96(%rsp,%r10), %xmm2
    movsd   %xmm2, 8(%r9)

    /* flux2 = F2 + S*(rho*v*r - U2) */
    movsd   64(%rsp,%r10), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   64(%rsp,%r10), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   104(%rsp,%r10), %xmm2
    movsd   %xmm2, 16(%r9)

    /* flux3 = F3 + S*(rho*w*r - U3) */
    movsd   72(%rsp,%r10), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   72(%rsp,%r10), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   112(%rsp,%r10), %xmm2
    movsd   %xmm2, 24(%r9)

    /* flux4 = F4 + S*(E*r + (ps*qs - p*u)/(S-qs) - U4) */
    movapd  %xmm4, %xmm2
    mulsd   %xmm3, %xmm2        /* ps*qs */
    movsd   32(%rsp,%r10), %xmm8
    mulsd   8(%rsp,%r10), %xmm8 /* p*u */
    subsd   %xmm8, %xmm2
    divsd   %xmm5, %xmm2        /* /(S-qs) */
    movsd   40(%rsp,%r10), %xmm8
    mulsd   %xmm1, %xmm8        /* E*r */
    addsd   %xmm2, %xmm8        /* star4 */
    subsd   80(%rsp,%r10), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   120(%rsp,%r10), %xmm8
    movsd   %xmm8, 32(%r9)
    jmp     .Lnext

    /* ================= HLLE ================= */
.Lhlle:
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm15       /* SL vs 0 */
    ja      .LcopyL             /* SL > 0 -> left physical flux */
    comisd  %xmm7, %xmm1        /* 0 vs SR */
    ja      .LcopyR             /* SR < 0 -> right physical flux */

    /* flux = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movapd  %xmm7, %xmm2
    mulsd   %xmm15, %xmm2       /* SR*SL */
    movapd  %xmm7, %xmm3
    subsd   %xmm15, %xmm3       /* SR-SL */
    xor     %r10d, %r10d
.Lhlle_loop:
    movsd   88(%rsp,%r10), %xmm4    /* FL */
    mulsd   %xmm7, %xmm4            /* SR*FL */
    movsd   216(%rsp,%r10), %xmm5   /* FR */
    mulsd   %xmm15, %xmm5           /* SL*FR */
    subsd   %xmm5, %xmm4
    movsd   176(%rsp,%r10), %xmm6   /* UR */
    subsd   48(%rsp,%r10), %xmm6    /* UR-UL */
    mulsd   %xmm2, %xmm6            /* *(SR*SL) */
    addsd   %xmm6, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, (%r9,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      .Lhlle_loop
    jmp     .Lnext

    /* ================= copies ================= */
.LcopyL:
    movsd   88(%rsp), %xmm1
    movsd   %xmm1, (%r9)
    movsd   96(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   104(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   112(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   120(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.LcopyR:
    movsd   216(%rsp), %xmm1
    movsd   %xmm1, (%r9)
    movsd   224(%rsp), %xmm1
    movsd   %xmm1, 8(%r9)
    movsd   232(%rsp), %xmm1
    movsd   %xmm1, 16(%r9)
    movsd   240(%rsp), %xmm1
    movsd   %xmm1, 24(%r9)
    movsd   248(%rsp), %xmm1
    movsd   %xmm1, 32(%r9)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, (%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm1, 16(%r9)
    movsd   %xmm1, 24(%r9)
    movsd   %xmm1, 32(%r9)

.Lnext:
    add     $56, %rdx           /* next face states */
    add     $56, %rsi
    add     $8, %rcx            /* next shock flag */
    add     $40, %r9            /* next flux slot */
    add     $1, %rax
    cmp     %rdi, %rax
    jle     .Lface_loop         /* faces 0..n */

    add     $256, %rsp
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
