/* spark_riemann: HLLC / HLL hybrid Riemann solver
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V AMD64:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 *
 * Register allocation inside the loop:
 *   r10 = f (face index)
 *   r11 = n  (loop bound, inclusive)
 *   rax = L pointer (qp + 7*f)
 *   rbx = R pointer (qm + 7*(f+1))
 *   rbp = F pointer (flux + 5*f)
 *   r12 = shock
 *   r13 = hybrid
 *   xmm15 = tiny
 *
 * The scalar states UL/UR/FL/FR and US are kept on the stack so we can
 * address them uniformly with an index, mirroring the C arrays.
 */

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* stack frame: 5 arrays of 5 doubles = 200 bytes; round up to 224 */
    sub     $224, %rsp

    /* Stack layout (relative to rsp):
     *    0 .. 39  : UL[5]
     *   40 .. 79  : UR[5]
     *   80 ..119  : FL[5]
     *  120 ..159  : FR[5]
     *  160 ..199  : US[5]
     */
    .set    OFF_UL, 0
    .set    OFF_UR, 40
    .set    OFF_FL, 80
    .set    OFF_FR, 120
    .set    OFF_US, 160

    mov     %rdi, %r11          /* r11 = n */
    mov     %rcx, %r12          /* r12 = shock */
    mov     %r8,  %r13          /* r13 = hybrid */
    mov     %rsi, %r14          /* r14 = qm */
    mov     %rdx, %r15          /* r15 = qp */
    vmovsd  %xmm0, %xmm0, %xmm15 /* xmm15 = tiny */

    xor     %r10, %r10          /* f = 0 */

.Lloop:
    cmp     %r11, %r10
    jg      .Ldone

    /* L = qp + 7*f ; R = qm + 7*(f+1) ; F = flux + 5*f */
    lea     (%r10,%r10,2), %rax     /* 3f */
    lea     (%rax,%rax,1), %rax     /* 6f */
    add     %r10, %rax              /* 7f */
    shl     $3, %rax                /* 56f bytes */
    lea     (%r15,%rax), %rax       /* L = qp + 7*f */
    lea     56(%r14,%rax), %rbx     /* R = qm + 7*f + 56 ... careful */
    /* The above lea used rax which already contains qp+..., fix below. */
    lea     (%r10,%r10,2), %rbx
    lea     (%rbx,%rbx,1), %rbx
    add     %r10, %rbx
    shl     $3, %rbx                /* 56f */
    lea     56(%r14,%rbx), %rbx     /* R = qm + 7*(f+1) */

    lea     (%r10,%r10,4), %rbp     /* 5f */
    shl     $3, %rbp
    add     %r9, %rbp               /* F = flux + 5*f */

    /* ---- load primary scalars ---- */
    vmovsd  0(%rax),  %xmm1         /* rL */
    vmovsd  8(%rax),  %xmm2         /* uL */
    vmovsd  32(%rax), %xmm3         /* pL */
    vmovsd  0(%rbx),  %xmm4         /* rR */
    vmovsd  8(%rbx),  %xmm5         /* uR */
    vmovsd  32(%rbx), %xmm6         /* pR */

    /* ---- tiny guard: if any of rL,rR,pL,pR is in (0,tiny) -> zero flux ---- */
    vxorpd  %xmm0, %xmm0, %xmm0     /* 0.0 */

    /* rL < tiny && rL > 0 */
    vcmpltsd %xmm15, %xmm1, %xmm7
    vcmpltsd %xmm1,  %xmm0, %xmm8
    vandpd  %xmm8, %xmm7, %xmm7
    /* rR */
    vcmpltsd %xmm15, %xmm4, %xmm9
    vcmpltsd %xmm4,  %xmm0, %xmm8
    vandpd  %xmm8, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7
    /* pL */
    vcmpltsd %xmm15, %xmm3, %xmm9
    vcmpltsd %xmm3,  %xmm0, %xmm8
    vandpd  %xmm8, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7
    /* pR */
    vcmpltsd %xmm15, %xmm6, %xmm9
    vcmpltsd %xmm6,  %xmm0, %xmm8
    vandpd  %xmm8, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7

    vmovmskpd %xmm7, %edi
    test    $1, %edi
    jz      .Lno_tiny

    /* zero the five flux components */
    vmovsd  %xmm0, 0(%rbp)
    vmovsd  %xmm0, 8(%rbp)
    vmovsd  %xmm0, 16(%rbp)
    vmovsd  %xmm0, 24(%rbp)
    vmovsd  %xmm0, 32(%rbp)
    jmp     .Lnext

.Lno_tiny:
    /* ---- sound speeds ----
     * cL = sqrt(gamcL * pL / rL), cR = sqrt(gamcR * pR / rR)
     */
    vmovsd  40(%rax), %xmm7         /* gamcL */
    vmulsd  %xmm3, %xmm7, %xmm7     /* gamcL*pL */
    vdivsd  %xmm1, %xmm7, %xmm7     /* /rL */
    vsqrtsd %xmm7, %xmm7, %xmm7     /* cL */

    vmovsd  40(%rbx), %xmm8         /* gamcR */
    vmulsd  %xmm6, %xmm8, %xmm8
    vdivsd  %xmm4, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8     /* cR */

    /* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
    vsubsd  %xmm7, %xmm2, %xmm9     /* uL-cL */
    vsubsd  %xmm8, %xmm5, %xmm10    /* uR-cR */
    /* C: a < b ? a : b  ->  minsd with b as dst-source ordering:
     *   vminsd src1=b, src2=a? Use explicit select to match C exactly for
     *   ordinary finite values: minsd(x,y) returns y if comparison false.
     *   We want (uL-cL < uR-cR) ? uL-cL : uR-cR
     *   vminsd %xmm_second, %xmm_first, dst computes
     *     dst = (first < second) ? first : second   -- with
     *   vminsd a, b, dst  =>  dst = min(b, a) = (b<a)? b : a
     *   So we need b = uL-cL (xmm9), a = uR-cR (xmm10).
     */
    vminsd  %xmm10, %xmm9, %xmm11   /* SL */

    vaddsd  %xmm7, %xmm2, %xmm12    /* uL+cL */
    vaddsd  %xmm8, %xmm5, %xmm13    /* uR+cR */
    /* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR
     * vmaxsd a, b, dst => dst = (b>a)? b : a ; b = uL+cL, a = uR+cR
     */
    vmaxsd  %xmm13, %xmm12, %xmm14  /* SR */

    /* xmm11 = SL, xmm14 = SR, keep them for the rest of the iteration. */

    /* ---- conserved states and physical fluxes ---- */
    /* Left side */
    vmovsd  16(%rax), %xmm12        /* vyL */
    vmovsd  24(%rax), %xmm13        /* vzL */

    vmovsd  %xmm1, OFF_UL+0(%rsp)   /* UL[0] = rL */
    vmulsd  %xmm2, %xmm1, %xmm0
    vmovsd  %xmm0, OFF_UL+8(%rsp)   /* UL[1] = rL*uL */
    vmulsd  %xmm12, %xmm1, %xmm0
    vmovsd  %xmm0, OFF_UL+16(%rsp)  /* UL[2] = rL*vyL */
    vmulsd  %xmm13, %xmm1, %xmm0
    vmovsd  %xmm0, OFF_UL+24(%rsp)  /* UL[3] = rL*vzL */

    /* u2L = uL^2 + vyL^2 + vzL^2 */
    vmulsd  %xmm2,  %xmm2,  %xmm0
    vmulsd  %xmm12, %xmm12, %xmm9
    vaddsd  %xmm9,  %xmm0,  %xmm0
    vmulsd  %xmm13, %xmm13, %xmm9
    vaddsd  %xmm9,  %xmm0,  %xmm0   /* u2L */
    vmulsd  %xmm1, %xmm0, %xmm0     /* rL*u2L */
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vaddsd  48(%rax), %xmm0, %xmm0  /* + rhoeL */
    vmovsd  %xmm0, OFF_UL+32(%rsp)  /* UL[4] */
    vmovsd  %xmm0, %xmm0, %xmm9     /* xmm9 = UL[4] (energy) */

    /* FL */
    vmulsd  %xmm2, %xmm1, %xmm10    /* FL[0] = rL*uL */
    vmovsd  %xmm10, OFF_FL+0(%rsp)
    vmulsd  %xmm2, %xmm10, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0     /* FL[0]*uL + pL */
    vmovsd  %xmm0, OFF_FL+8(%rsp)
    vmulsd  %xmm12, %xmm10, %xmm0
    vmovsd  %xmm0, OFF_FL+16(%rsp)
    vmulsd  %xmm13, %xmm10, %xmm0
    vmovsd  %xmm0, OFF_FL+24(%rsp)
    vaddsd  %xmm3, %xmm9, %xmm0     /* UL[4] + pL */
    vmulsd  %xmm2, %xmm0, %xmm0     /* * uL */
    vmovsd  %xmm0, OFF_FL+32(%rsp)

    /* Right side */
    vmovsd  16(%rbx), %xmm12        /* vyR */
    vmovsd  24(%rbx), %xmm13        /* vzR */

    vmovsd  %xmm4, OFF_UR+0(%rsp)
    vmulsd  %xmm5, %xmm4, %xmm0
    vmovsd  %xmm0, OFF_UR+8(%rsp)
    vmulsd  %xmm12, %xmm4, %xmm0
    vmovsd  %xmm0, OFF_UR+16(%rsp)
    vmulsd  %xmm13, %xmm4, %xmm0
    vmovsd  %xmm0, OFF_UR+24(%rsp)

    vmulsd  %xmm5,  %xmm5,  %xmm0
    vmulsd  %xmm12, %xmm12, %xmm9
    vaddsd  %xmm9,  %xmm0,  %xmm0
    vmulsd  %xmm13, %xmm13, %xmm9
    vaddsd  %xmm9,  %xmm0,  %xmm0   /* u2R */
    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vaddsd  48(%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, OFF_UR+32(%rsp)
    vmovsd  %xmm0, %xmm0, %xmm9     /* UR[4] */

    vmulsd  %xmm5, %xmm4, %xmm10    /* FR[0] = rR*uR */
    vmovsd  %xmm10, OFF_FR+0(%rsp)
    vmulsd  %xmm5, %xmm10, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_FR+8(%rsp)
    vmulsd  %xmm12, %xmm10, %xmm0
    vmovsd  %xmm0, OFF_FR+16(%rsp)
    vmulsd  %xmm13, %xmm10, %xmm0
    vmovsd  %xmm0, OFF_FR+24(%rsp)
    vaddsd  %xmm6, %xmm9, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_FR+32(%rsp)

    /* ---- hybrid HLL branch ---- */
    test    %r13, %r13
    jz      .Lhllc
    mov     (%r12,%r10,8), %rdi         /* shock[f] */
    or      8(%r12,%r10,8), %rdi        /* | shock[f+1] */
    test    %rdi, %rdi
    jz      .Lhllc

    /* HLL */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcmpltsd %xmm11, %xmm0, %xmm7       /* 0 < SL  i.e. SL > 0 */
    vmovmskpd %xmm7, %edi
    test    $1, %edi
    jnz     .Lcopy_FL

    vcmpltsd %xmm0, %xmm14, %xmm7       /* SR < 0 */
    vmovmskpd %xmm7, %edi
    test    $1, %edi
    jnz     .Lcopy_FR

    /* F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL) */
    vsubsd  %xmm11, %xmm14, %xmm8       /* SR - SL */
    vmulsd  %xmm11, %xmm14, %xmm9       /* SR*SL */
    xor     %rdi, %rdi
.Lhll_v:
    vmovsd  OFF_FL(%rsp,%rdi,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0        /* SR*FL[v] */
    vmovsd  OFF_FR(%rsp,%rdi,8), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1        /* SL*FR[v] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  OFF_UR(%rsp,%rdi,8), %xmm1
    vsubsd  OFF_UL(%rsp,%rdi,8), %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rdi,8)
    inc     %rdi
    cmp     $5, %rdi
    jl      .Lhll_v
    jmp     .Lnext

.Lhllc:
    /* if (SL >= 0.0) -> FL */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcmplesd %xmm11, %xmm0, %xmm7       /* 0 <= SL */
    vmovmskpd %xmm7, %edi
    test    $1, %edi
    jnz     .Lcopy_FL

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
     *      / (rR*(SR-uR) - rL*(SL-uL))
     */
    vsubsd  %xmm5, %xmm14, %xmm12       /* nR = SR - uR */
    vsubsd  %xmm2, %xmm11, %xmm13       /* nL = SL - uL */

    vmulsd  %xmm5, %xmm4, %xmm0         /* rR*uR */
    vmulsd  %xmm12, %xmm0, %xmm0        /* rR*uR*nR */
    vmulsd  %xmm2, %xmm1, %xmm7         /* rL*uL */
    vmulsd  %xmm13, %xmm7, %xmm7        /* rL*uL*nL */
    vsubsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0         /* + pL */
    vsubsd  %xmm6, %xmm0, %xmm0         /* - pR */

    vmulsd  %xmm12, %xmm4, %xmm7        /* rR*nR */
    vmulsd  %xmm13, %xmm1, %xmm8        /* rL*nL */
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm7, %xmm0, %xmm0         /* qs */
    vmovsd  %xmm0, %xmm0, %xmm10        /* xmm10 = qs */

    /* ps = rL*nL*(qs - uL) + pL */
    vsubsd  %xmm2, %xmm10, %xmm7
    vmulsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7         /* ps */

    /* branch on qs >= 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcmplesd %xmm10, %xmm0, %xmm8       /* 0 <= qs */
    vmovmskpd %xmm8, %edi
    test    $1, %edi
    jnz     .Lstar_left

    /* else if (SR >= 0.0) */
    vcmplesd %xmm14, %xmm0, %xmm8
    vmovmskpd %xmm8, %edi
    test    $1, %edi
    jnz     .Lstar_right

    jmp     .Lcopy_FR

.Lstar_left:
    /* S = SL ; U = UL ; FF = FL ; dL = SL - qs ; ratio = nL/dL */
    vsubsd  %xmm10, %xmm11, %xmm8       /* dL = SL - qs */
    vdivsd  %xmm8, %xmm13, %xmm9        /* nL/dL */

    vmovsd  OFF_UL+0(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0         /* US[0] */
    vmovsd  %xmm0, OFF_US+0(%rsp)
    vmulsd  %xmm10, %xmm0, %xmm1        /* US[1] = US[0]*qs */
    vmovsd  %xmm1, OFF_US+8(%rsp)
    vmovsd  OFF_UL+16(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+16(%rsp)
    vmovsd  OFF_UL+24(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+24(%rsp)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    vmovsd  OFF_UL+32(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm7, %xmm1        /* ps*qs */
    vmulsd  %xmm2,  %xmm3, %xmm12       /* pL*uL */
    vsubsd  %xmm12, %xmm1, %xmm1
    vdivsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+32(%rsp)

    vmovsd  %xmm11, %xmm11, %xmm14      /* S = SL (reuse xmm14 as S) */
    mov     $OFF_UL, %esi               /* U base */
    mov     $OFF_FL, %edx               /* FF base */
    jmp     .Lstar_combine

.Lstar_right:
    /* S = SR ; U = UR ; FF = FR ; dR = SR - qs ; ratio = nR/dR */
    vsubsd  %xmm10, %xmm14, %xmm8       /* dR = SR - qs */
    vdivsd  %xmm8, %xmm12, %xmm9        /* nR/dR */

    vmovsd  OFF_UR+0(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+0(%rsp)
    vmulsd  %xmm10, %xmm0, %xmm1
    vmovsd  %xmm1, OFF_US+8(%rsp)
    vmovsd  OFF_UR+16(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+16(%rsp)
    vmovsd  OFF_UR+24(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+24(%rsp)
    vmovsd  OFF_UR+32(%rsp), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm7, %xmm1        /* ps*qs */
    vmulsd  %xmm5,  %xmm6, %xmm12       /* pR*uR */
    vsubsd  %xmm12, %xmm1, %xmm1
    vdivsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_US+32(%rsp)

    /* S = SR already in xmm14 */
    mov     $OFF_UR, %esi
    mov     $OFF_FR, %edx

.Lstar_combine:
    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    mov     %rsi, %rsi
    mov     %rdx, %rdx
    xor     %rdi, %rdi
.Lstar_v:
    vmovsd  OFF_US(%rsp,%rdi,8), %xmm0
    lea     (%rsp,%rsi), %r8
    vsubsd  (%r8,%rdi,8), %xmm0, %xmm0  /* US[v] - U[v] */
    vmulsd  %xmm14, %xmm0, %xmm0        /* S * (...) */
    lea     (%rsp,%rdx), %r8
    vaddsd  (%r8,%rdi,8), %xmm0, %xmm0  /* + FF[v] */
    vmovsd  %xmm0, (%rbp,%rdi,8)
    inc     %rdi
    cmp     $5, %rdi
    jl      .Lstar_v
    jmp     .Lnext

.Lcopy_FL:
    vmovsd  OFF_FL+0(%rsp),  %xmm0
    vmovsd  %xmm0, 0(%rbp)
    vmovsd  OFF_FL+8(%rsp),  %xmm0
    vmovsd  %xmm0, 8(%rbp)
    vmovsd  OFF_FL+16(%rsp), %xmm0
    vmovsd  %xmm0, 16(%rbp)
    vmovsd  OFF_FL+24(%rsp), %xmm0
    vmovsd  %xmm0, 24(%rbp)
    vmovsd  OFF_FL+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%rbp)
    jmp     .Lnext

.Lcopy_FR:
    vmovsd  OFF_FR+0(%rsp),  %xmm0
    vmovsd  %xmm0, 0(%rbp)
    vmovsd  OFF_FR+8(%rsp),  %xmm0
    vmovsd  %xmm0, 8(%rbp)
    vmovsd  OFF_FR+16(%rsp), %xmm0
    vmovsd  %xmm0, 16(%rbp)
    vmovsd  OFF_FR+24(%rsp), %xmm0
    vmovsd  %xmm0, 24(%rbp)
    vmovsd  OFF_FR+32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%rbp)

.Lnext:
    inc     %r10
    jmp     .Lloop

.Ldone:
    add     $224, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align  8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
