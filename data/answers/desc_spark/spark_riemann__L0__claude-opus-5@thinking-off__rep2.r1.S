    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
   xmm0 = tiny, r9 = flux

   offsets within a 7-double state:
     DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48
*/

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $256, %rsp

/* stack frame layout (relative to rsp):
     0   .. 39  : UL[0..4]
     40  .. 79  : UR[0..4]
     80  .. 119 : FL[0..4]
     120 .. 159 : FR[0..4]
     160 .. 199 : US[0..4]
*/

    vmovsd  %xmm0, -64(%rbp)        /* tiny saved */

    xor     %r10, %r10              /* f = 0 */
    mov     %rdi, %r11              /* n */

.Lloop:
    /* L = qp + 7*f ; R = qm + 7*(f+1) */
    mov     %r10, %rax
    shl     $3, %rax                /* 8f */
    sub     %r10, %rax              /* 7f */
    shl     $3, %rax                /* 56*f (bytes) */
    lea     (%rdx,%rax), %r12       /* L = qp + 56*f */
    lea     56(%rsi,%rax), %r13     /* R = qm + 56*(f+1) */

    mov     %r10, %rax
    lea     (%rax,%rax,4), %rax     /* 5f */
    shl     $3, %rax
    lea     (%r9,%rax), %r14        /* F = flux + 5*f */

    /* load states */
    vmovsd  0(%r12), %xmm1          /* rL */
    vmovsd  8(%r12), %xmm2          /* uL */
    vmovsd  32(%r12), %xmm3         /* pL */
    vmovsd  0(%r13), %xmm4          /* rR */
    vmovsd  8(%r13), %xmm5          /* uR */
    vmovsd  32(%r13), %xmm6         /* pR */

    vmovsd  -64(%rbp), %xmm0        /* tiny */
    vxorpd  %xmm7, %xmm7, %xmm7     /* 0.0 */

    /* check (x < tiny && x > 0) for rL, rR, pL, pR */
    vcmpltsd %xmm0, %xmm1, %xmm8
    vcmpltsd %xmm1, %xmm7, %xmm9
    vandpd  %xmm9, %xmm8, %xmm8

    vcmpltsd %xmm0, %xmm4, %xmm9
    vcmpltsd %xmm4, %xmm7, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm8, %xmm8

    vcmpltsd %xmm0, %xmm3, %xmm9
    vcmpltsd %xmm3, %xmm7, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm8, %xmm8

    vcmpltsd %xmm0, %xmm6, %xmm9
    vcmpltsd %xmm6, %xmm7, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm8, %xmm8

    vmovmskpd %xmm8, %eax
    test    $1, %eax
    jz      .Lno_zero

    /* zero the five flux components */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)
    vmovsd  %xmm0, 8(%r14)
    vmovsd  %xmm0, 16(%r14)
    vmovsd  %xmm0, 24(%r14)
    vmovsd  %xmm0, 32(%r14)
    jmp     .Lnext

.Lno_zero:
    /* cL = sqrt(gamcL * pL / rL) */
    vmovsd  40(%r12), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vdivsd  %xmm1, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8     /* cL */
    vmovsd  40(%r13), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    vdivsd  %xmm4, %xmm9, %xmm9
    vsqrtsd %xmm9, %xmm9, %xmm9     /* cR */

    /* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR */
    vsubsd  %xmm8, %xmm2, %xmm10    /* uL-cL */
    vsubsd  %xmm9, %xmm5, %xmm11    /* uR-cR */
    vcmpltsd %xmm11, %xmm10, %xmm12
    vblendvpd %xmm12, %xmm10, %xmm11, %xmm13   /* SL */
    /* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
    vaddsd  %xmm8, %xmm2, %xmm10    /* uL+cL */
    vaddsd  %xmm9, %xmm5, %xmm11    /* uR+cR */
    vcmpltsd %xmm10, %xmm11, %xmm12 /* uR+cR < uL+cL */
    vblendvpd %xmm12, %xmm10, %xmm11, %xmm14   /* SR */

    /* ---- UL ---- */
    vmovsd  16(%r12), %xmm8
    vmovsd  24(%r12), %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vmulsd  %xmm8, %xmm8, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm9, %xmm9, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10  /* u2L */
    vmovsd  %xmm1, 0(%rsp)          /* UL[0] = rL */
    vmulsd  %xmm1, %xmm2, %xmm11
    vmovsd  %xmm11, 8(%rsp)         /* UL[1] */
    vmulsd  %xmm1, %xmm8, %xmm11
    vmovsd  %xmm11, 16(%rsp)        /* UL[2] */
    vmulsd  %xmm1, %xmm9, %xmm11
    vmovsd  %xmm11, 24(%rsp)        /* UL[3] */
    vmulsd  %xmm1, %xmm10, %xmm10
    vmulsd  .Lhalf(%rip), %xmm10, %xmm10
    vaddsd  48(%r12), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rsp)        /* UL[4] */

    /* ---- FL ---- */
    vmulsd  %xmm1, %xmm2, %xmm11    /* FL0 = rL*uL */
    vmovsd  %xmm11, 80(%rsp)
    vmulsd  %xmm2, %xmm11, %xmm12
    vaddsd  %xmm3, %xmm12, %xmm12
    vmovsd  %xmm12, 88(%rsp)        /* FL1 */
    vmulsd  %xmm8, %xmm11, %xmm12
    vmovsd  %xmm12, 96(%rsp)        /* FL2 */
    vmulsd  %xmm9, %xmm11, %xmm12
    vmovsd  %xmm12, 104(%rsp)       /* FL3 */
    vaddsd  %xmm3, %xmm10, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmovsd  %xmm12, 112(%rsp)       /* FL4 */

    /* ---- UR ---- */
    vmovsd  16(%r13), %xmm8
    vmovsd  24(%r13), %xmm9
    vmulsd  %xmm5, %xmm5, %xmm10
    vmulsd  %xmm8, %xmm8, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm9, %xmm9, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10  /* u2R */
    vmovsd  %xmm4, 40(%rsp)         /* UR[0] */
    vmulsd  %xmm4, %xmm5, %xmm11
    vmovsd  %xmm11, 48(%rsp)        /* UR[1] */
    vmulsd  %xmm4, %xmm8, %xmm11
    vmovsd  %xmm11, 56(%rsp)        /* UR[2] */
    vmulsd  %xmm4, %xmm9, %xmm11
    vmovsd  %xmm11, 64(%rsp)        /* UR[3] */
    vmulsd  %xmm4, %xmm10, %xmm10
    vmulsd  .Lhalf(%rip), %xmm10, %xmm10
    vaddsd  48(%r13), %xmm10, %xmm10
    vmovsd  %xmm10, 72(%rsp)        /* UR[4] */

    /* ---- FR ---- */
    vmulsd  %xmm4, %xmm5, %xmm11    /* FR0 = rR*uR */
    vmovsd  %xmm11, 120(%rsp)
    vmulsd  %xmm5, %xmm11, %xmm12
    vaddsd  %xmm6, %xmm12, %xmm12
    vmovsd  %xmm12, 128(%rsp)       /* FR1 */
    vmulsd  %xmm8, %xmm11, %xmm12
    vmovsd  %xmm12, 136(%rsp)       /* FR2 */
    vmulsd  %xmm9, %xmm11, %xmm12
    vmovsd  %xmm12, 144(%rsp)       /* FR3 */
    vaddsd  %xmm6, %xmm10, %xmm12
    vmulsd  %xmm5, %xmm12, %xmm12
    vmovsd  %xmm12, 152(%rsp)       /* FR4 */

    /* ---- hybrid branch ---- */
    test    %r8, %r8
    jz      .Lnot_hybrid
    mov     (%rcx,%r10,8), %rax     /* shock[f] */
    or      8(%rcx,%r10,8), %rax    /* shock[f+1] */
    test    %rax, %rax
    jz      .Lnot_hybrid

    vxorpd  %xmm0, %xmm0, %xmm0
    vcmpltsd %xmm13, %xmm0, %xmm15  /* 0 < SL  => SL > 0 */
    vmovmskpd %xmm15, %eax
    test    $1, %eax
    jnz     .Lcopy_FL

    vcmpltsd %xmm0, %xmm14, %xmm15  /* SR < 0 */
    vmovmskpd %xmm15, %eax
    test    $1, %eax
    jnz     .Lcopy_FR

    /* HLL average */
    vsubsd  %xmm13, %xmm14, %xmm15  /* SR - SL */
    vmulsd  %xmm14, %xmm13, %xmm12  /* SR*SL */
    xor     %rax, %rax
.Lhll:
    vmovsd  80(%rsp,%rax,8), %xmm0  /* FL[v] */
    vmulsd  %xmm14, %xmm0, %xmm0    /* SR*FL */
    vmovsd  120(%rsp,%rax,8), %xmm1 /* FR[v] */
    vmulsd  %xmm13, %xmm1, %xmm1    /* SL*FR */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  40(%rsp,%rax,8), %xmm1  /* UR[v] */
    vsubsd  0(%rsp,%rax,8), %xmm1, %xmm1 /* UR-UL */
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lhll
    jmp     .Lnext

.Lcopy_FL:
    vmovsd  80(%rsp), %xmm0
    vmovsd  %xmm0, 0(%r14)
    vmovsd  88(%rsp), %xmm0
    vmovsd  %xmm0, 8(%r14)
    vmovsd  96(%rsp), %xmm0
    vmovsd  %xmm0, 16(%r14)
    vmovsd  104(%rsp), %xmm0
    vmovsd  %xmm0, 24(%r14)
    vmovsd  112(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r14)
    jmp     .Lnext

.Lcopy_FR:
    vmovsd  120(%rsp), %xmm0
    vmovsd  %xmm0, 0(%r14)
    vmovsd  128(%rsp), %xmm0
    vmovsd  %xmm0, 8(%r14)
    vmovsd  136(%rsp), %xmm0
    vmovsd  %xmm0, 16(%r14)
    vmovsd  144(%rsp), %xmm0
    vmovsd  %xmm0, 24(%r14)
    vmovsd  152(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r14)
    jmp     .Lnext

.Lnot_hybrid:
    /* if SL >= 0.0 then copy FL */
    vxorpd  %xmm0, %xmm0, %xmm0
    vcmplesd %xmm13, %xmm0, %xmm15  /* 0 <= SL */
    vmovmskpd %xmm15, %eax
    test    $1, %eax
    jnz     .Lcopy_FL

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
            / (rR*(SR-uR) - rL*(SL-uL)) */
    vsubsd  %xmm5, %xmm14, %xmm8    /* nR = SR-uR */
    vsubsd  %xmm2, %xmm13, %xmm7    /* nL = SL-uL */
    vmulsd  %xmm4, %xmm8, %xmm10    /* rR*nR */
    vmulsd  %xmm1, %xmm7, %xmm11    /* rL*nL */
    vmulsd  %xmm5, %xmm10, %xmm0    /* rR*uR*nR */
    vmulsd  %xmm2, %xmm11, %xmm12   /* rL*uL*nL */
    vsubsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0     /* numerator */
    vsubsd  %xmm11, %xmm10, %xmm12  /* denominator */
    vdivsd  %xmm12, %xmm0, %xmm0    /* qs */

    /* ps = rL*nL*(qs-uL) + pL */
    vsubsd  %xmm2, %xmm0, %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm3, %xmm12, %xmm12   /* ps */

    /* qs >= 0 ? */
    vxorpd  %xmm15, %xmm15, %xmm15
    vcmplesd %xmm0, %xmm15, %xmm9   /* 0 <= qs */
    vmovmskpd %xmm9, %eax
    test    $1, %eax
    jnz     .Lstar_left

    /* SR >= 0 ? */
    vcmplesd %xmm14, %xmm15, %xmm9
    vmovmskpd %xmm9, %eax
    test    $1, %eax
    jz      .Lcopy_FR

    /* ---- right star state ---- */
    /* nR in xmm8, dR = SR - qs */
    vsubsd  %xmm0, %xmm14, %xmm9    /* dR */
    vdivsd  %xmm9, %xmm8, %xmm10    /* nR/dR */
    vmovsd  40(%rsp), %xmm1         /* UR[0] */
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 160(%rsp)        /* US[0] */
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 168(%rsp)        /* US[1] */
    vmovsd  56(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 176(%rsp)        /* US[2] */
    vmovsd  64(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 184(%rsp)        /* US[3] */
    vmovsd  72(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm12, %xmm2    /* ps*qs */
    vmulsd  %xmm5, %xmm6, %xmm3     /* pR*uR */
    vsubsd  %xmm3, %xmm2, %xmm2
    vdivsd  %xmm9, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, 192(%rsp)        /* US[4] */

    /* F[v] = FR[v] + SR*(US[v]-UR[v]) */
    xor     %rax, %rax
.Lfinr:
    vmovsd  160(%rsp,%rax,8), %xmm1
    vsubsd  40(%rsp,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  120(%rsp,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lfinr
    jmp     .Lnext

.Lstar_left:
    /* nL in xmm7, dL = SL - qs */
    vsubsd  %xmm0, %xmm13, %xmm9    /* dL */
    vdivsd  %xmm9, %xmm7, %xmm10    /* nL/dL */
    vmovsd  0(%rsp), %xmm1          /* UL[0] */
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 160(%rsp)        /* US[0] */
    vmulsd  %xmm0, %xmm1, %xmm4
    vmovsd  %xmm4, 168(%rsp)        /* US[1] */
    vmovsd  16(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 176(%rsp)        /* US[2] */
    vmovsd  24(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, 184(%rsp)        /* US[3] */
    vmovsd  32(%rsp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm12, %xmm4    /* ps*qs */
    vmulsd  %xmm2, %xmm3, %xmm5     /* pL*uL */
    vsubsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, 192(%rsp)        /* US[4] */

    /* F[v] = FL[v] + SL*(US[v]-UL[v]) */
    xor     %rax, %rax
.Lfinl:
    vmovsd  160(%rsp,%rax,8), %xmm1
    vsubsd  0(%rsp,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  80(%rsp,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lfinl

.Lnext:
    inc     %r10
    cmp     %r11, %r10
    jle     .Lloop

    add     $256, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
