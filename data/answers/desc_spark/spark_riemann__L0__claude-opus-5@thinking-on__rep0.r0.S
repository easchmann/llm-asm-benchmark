/* spark_riemann: HLLC/HLL Riemann solver, x86-64 System V, AT&T syntax */
/* call-id: 991012 */

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000        /* 0.5 */

    .text
    .globl spark_riemann
    .type  spark_riemann, @function

/* ---- macro: if (x < tiny && x > 0) -> zero flux ---- */
.macro CHKTINY r
    vcomisd %xmm15, \r
    jae     9f
    vcomisd %xmm14, \r
    ja      .Lzero
9:
.endm

/*
 * Arguments:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0= tiny
 *   r9  = flux
 *
 * Stack frame (relative to rsp):
 *     0 : UL[5]
 *    40 : UR[5]
 *    80 : FL[5]
 *   120 : FR[5]
 *   160 : US[5]
 *   200 : rL      208 : uL      216 : pL
 *   224 : rR      232 : uR      240 : pR
 *   248 : SL      256 : SR
 *   264 : qs
 *   272 : nL      280 : dL
 *   288 : nR      296 : dR
 *
 * Persistent registers:
 *   rbp = n, rbx = qp, r12 = qm, r13 = shock, r14 = flux, r15 = hybrid
 *   rax = f, rsi = L, rdi = R, r8 = F
 *   xmm15 = tiny, xmm14 = 0.0
 */

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $360, %rsp

    mov     %rdi, %rbp              /* n      */
    mov     %rdx, %rbx              /* qp     */
    mov     %rsi, %r12              /* qm     */
    mov     %rcx, %r13              /* shock  */
    mov     %r8,  %r15              /* hybrid */
    mov     %r9,  %r14              /* flux   */
    vmovapd %xmm0, %xmm15           /* tiny   */
    vxorpd  %xmm14, %xmm14, %xmm14  /* 0.0    */

    xor     %eax, %eax              /* f = 0  */

/* ================= main loop ================= */
.Lloop:
    mov     %rax, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %rsi       /* L = qp + 7*f      */
    lea     56(%r12,%rcx), %rdi     /* R = qm + 7*(f+1)  */
    mov     %rax, %rcx
    imul    $40, %rcx, %rcx
    lea     (%r14,%rcx), %r8        /* F = flux + 5*f    */

    /* ---- load primary scalars and apply "tiny" test ---- */
    vmovsd  (%rsi), %xmm0           /* rL */
    CHKTINY %xmm0
    vmovsd  (%rdi), %xmm1           /* rR */
    CHKTINY %xmm1
    vmovsd  32(%rsi), %xmm2         /* pL */
    CHKTINY %xmm2
    vmovsd  32(%rdi), %xmm3         /* pR */
    CHKTINY %xmm3

    vmovsd  %xmm0, 200(%rsp)
    vmovsd  %xmm2, 216(%rsp)
    vmovsd  %xmm1, 224(%rsp)
    vmovsd  %xmm3, 240(%rsp)
    vmovsd  8(%rsi), %xmm4          /* uL */
    vmovsd  %xmm4, 208(%rsp)
    vmovsd  8(%rdi), %xmm5          /* uR */
    vmovsd  %xmm5, 232(%rsp)

    /* ---- sound speeds ---- */
    vmovsd  40(%rsi), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm0, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6     /* cL */
    vmovsd  40(%rdi), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7     /* cR */

    /* ---- SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) ---- */
    vsubsd  %xmm6, %xmm4, %xmm8
    vsubsd  %xmm7, %xmm5, %xmm9
    vminsd  %xmm9, %xmm8, %xmm10    /* SL */
    vaddsd  %xmm6, %xmm4, %xmm8
    vaddsd  %xmm7, %xmm5, %xmm9
    vmaxsd  %xmm9, %xmm8, %xmm11    /* SR */
    vmovsd  %xmm10, 248(%rsp)
    vmovsd  %xmm11, 256(%rsp)

    /* ================= left state ================= */
    vmovsd  16(%rsi), %xmm8         /* vyL */
    vmovsd  24(%rsi), %xmm9         /* vzL */
    vmulsd  %xmm4, %xmm4, %xmm12
    vmulsd  %xmm8, %xmm8, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm9, %xmm9, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12  /* u2L */

    vmovsd  %xmm0, 0(%rsp)          /* UL[0] = rL */
    vmulsd  %xmm4, %xmm0, %xmm13
    vmovsd  %xmm13, 8(%rsp)         /* UL[1] */
    vmulsd  %xmm8, %xmm0, %xmm13
    vmovsd  %xmm13, 16(%rsp)        /* UL[2] */
    vmulsd  %xmm9, %xmm0, %xmm13
    vmovsd  %xmm13, 24(%rsp)        /* UL[3] */
    vmovsd  .Lhalf(%rip), %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmulsd  %xmm12, %xmm13, %xmm13
    vaddsd  48(%rsi), %xmm13, %xmm13
    vmovsd  %xmm13, 32(%rsp)        /* UL[4] */

    vmovsd  8(%rsp), %xmm1          /* FL[0] = rL*uL */
    vmovsd  %xmm1, 80(%rsp)
    vmulsd  %xmm4, %xmm1, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vmovsd  %xmm10, 88(%rsp)        /* FL[1] */
    vmulsd  %xmm8, %xmm1, %xmm10
    vmovsd  %xmm10, 96(%rsp)        /* FL[2] */
    vmulsd  %xmm9, %xmm1, %xmm10
    vmovsd  %xmm10, 104(%rsp)       /* FL[3] */
    vaddsd  %xmm2, %xmm13, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 112(%rsp)       /* FL[4] */

    /* ================= right state ================= */
    vmovsd  (%rdi), %xmm0           /* rR */
    vmovsd  8(%rdi), %xmm4          /* uR */
    vmovsd  32(%rdi), %xmm2         /* pR */
    vmovsd  16(%rdi), %xmm8         /* vyR */
    vmovsd  24(%rdi), %xmm9         /* vzR */
    vmulsd  %xmm4, %xmm4, %xmm12
    vmulsd  %xmm8, %xmm8, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm9, %xmm9, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12  /* u2R */

    vmovsd  %xmm0, 40(%rsp)         /* UR[0] */
    vmulsd  %xmm4, %xmm0, %xmm13
    vmovsd  %xmm13, 48(%rsp)        /* UR[1] */
    vmulsd  %xmm8, %xmm0, %xmm13
    vmovsd  %xmm13, 56(%rsp)        /* UR[2] */
    vmulsd  %xmm9, %xmm0, %xmm13
    vmovsd  %xmm13, 64(%rsp)        /* UR[3] */
    vmovsd  .Lhalf(%rip), %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmulsd  %xmm12, %xmm13, %xmm13
    vaddsd  48(%rdi), %xmm13, %xmm13
    vmovsd  %xmm13, 72(%rsp)        /* UR[4] */

    vmovsd  48(%rsp), %xmm1         /* FR[0] = rR*uR */
    vmovsd  %xmm1, 120(%rsp)
    vmulsd  %xmm4, %xmm1, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vmovsd  %xmm10, 128(%rsp)       /* FR[1] */
    vmulsd  %xmm8, %xmm1, %xmm10
    vmovsd  %xmm10, 136(%rsp)       /* FR[2] */
    vmulsd  %xmm9, %xmm1, %xmm10
    vmovsd  %xmm10, 144(%rsp)       /* FR[3] */
    vaddsd  %xmm2, %xmm13, %xmm10
    vmulsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 152(%rsp)       /* FR[4] */

    /* ================= hybrid (HLL) branch ================= */
    test    %r15, %r15
    jz      .Lnohyb
    cmpq    $0, (%r13,%rax,8)       /* shock[f]   */
    jne     .Lhyb
    cmpq    $0, 8(%r13,%rax,8)      /* shock[f+1] */
    je      .Lnohyb
.Lhyb:
    vmovsd  248(%rsp), %xmm10       /* SL */
    vmovsd  256(%rsp), %xmm11       /* SR */
    vcomisd %xmm14, %xmm10
    ja      .Lcopy_FL               /* SL > 0 */
    vcomisd %xmm14, %xmm11
    jb      .Lcopy_FR               /* SR < 0 */

    vsubsd  %xmm10, %xmm11, %xmm12  /* SR - SL */
    vmulsd  %xmm10, %xmm11, %xmm13  /* SR * SL */
    xor     %ecx, %ecx
2:
    vmovsd  80(%rsp,%rcx,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0    /* SR*FL[v] */
    vmovsd  120(%rsp,%rcx,8), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1    /* SL*FR[v] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  40(%rsp,%rcx,8), %xmm1
    vsubsd  0(%rsp,%rcx,8), %xmm1, %xmm1  /* UR-UL */
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      2b
    jmp     .Lnext

    /* ================= HLLC branch ================= */
.Lnohyb:
    vmovsd  248(%rsp), %xmm10       /* SL */
    vmovsd  256(%rsp), %xmm11       /* SR */
    vcomisd %xmm14, %xmm10
    jae     .Lcopy_FL               /* SL >= 0 */

    vmovsd  224(%rsp), %xmm0        /* rR */
    vmovsd  232(%rsp), %xmm1        /* uR */
    vmovsd  200(%rsp), %xmm2        /* rL */
    vmovsd  208(%rsp), %xmm3        /* uL */
    vsubsd  %xmm1, %xmm11, %xmm4    /* nR = SR - uR */
    vsubsd  %xmm3, %xmm10, %xmm5    /* nL = SL - uL */
    vmovsd  %xmm5, 272(%rsp)
    vmovsd  %xmm4, 288(%rsp)

    vmulsd  %xmm1, %xmm0, %xmm6     /* rR*uR */
    vmulsd  %xmm4, %xmm6, %xmm6     /* *(SR-uR) */
    vmulsd  %xmm3, %xmm2, %xmm7     /* rL*uL */
    vmulsd  %xmm5, %xmm7, %xmm7     /* *(SL-uL) */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  216(%rsp), %xmm6, %xmm6 /* + pL */
    vsubsd  240(%rsp), %xmm6, %xmm6 /* - pR */
    vmulsd  %xmm4, %xmm0, %xmm8     /* rR*(SR-uR) */
    vmulsd  %xmm5, %xmm2, %xmm9     /* rL*(SL-uL) */
    vsubsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm6, %xmm6     /* qs */
    vmovsd  %xmm6, 264(%rsp)

    vsubsd  %xmm6, %xmm10, %xmm7    /* dL = SL - qs */
    vmovsd  %xmm7, 280(%rsp)
    vsubsd  %xmm6, %xmm11, %xmm9    /* dR = SR - qs */
    vmovsd  %xmm9, 296(%rsp)

    vmulsd  %xmm5, %xmm2, %xmm12    /* rL*nL */
    vsubsd  %xmm3, %xmm6, %xmm13    /* qs - uL */
    vmulsd  %xmm13, %xmm12, %xmm12
    vaddsd  216(%rsp), %xmm12, %xmm12   /* ps */

    vcomisd %xmm14, %xmm6
    jae     .LqsL                   /* qs >= 0 */
    vcomisd %xmm14, %xmm11
    jae     .LqsR                   /* SR >= 0 */
    jmp     .Lcopy_FR

.LqsL:
    mov     %rsp, %rsi              /* U  = UL */
    lea     80(%rsp), %rdi          /* FF = FL */
                                    /* xmm10 = S = SL, xmm5 = nL, xmm7 = dL */
    vmovsd  216(%rsp), %xmm1        /* pL */
    vmovsd  208(%rsp), %xmm2        /* uL */
    jmp     .Lstar

.LqsR:
    lea     40(%rsp), %rsi          /* U  = UR */
    lea     120(%rsp), %rdi         /* FF = FR */
    vmovapd %xmm11, %xmm10          /* S = SR */
    vmovsd  288(%rsp), %xmm5        /* nR */
    vmovsd  296(%rsp), %xmm7        /* dR */
    vmovsd  240(%rsp), %xmm1        /* pR */
    vmovsd  232(%rsp), %xmm2        /* uR */

.Lstar:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 160(%rsp)        /* US[0] */
    vmulsd  %xmm6, %xmm0, %xmm4
    vmovsd  %xmm4, 168(%rsp)        /* US[1] */
    vmovsd  16(%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 176(%rsp)        /* US[2] */
    vmovsd  24(%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 184(%rsp)        /* US[3] */
    vmovsd  32(%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm12, %xmm8    /* ps*qs */
    vmulsd  %xmm2, %xmm1, %xmm9     /* p*u   */
    vsubsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 192(%rsp)        /* US[4] */

    xor     %ecx, %ecx
3:
    vmovsd  160(%rsp,%rcx,8), %xmm0
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jl      3b
    jmp     .Lnext

    /* ================= helpers ================= */
.Lcopy_FL:
    vmovupd 80(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovupd 96(%rsp), %xmm0
    vmovupd %xmm0, 16(%r8)
    vmovsd  112(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext

.Lcopy_FR:
    vmovupd 120(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovupd 136(%rsp), %xmm0
    vmovupd %xmm0, 16(%r8)
    vmovsd  152(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%r8)
    vmovupd %xmm0, 16(%r8)
    vmovsd  %xmm0, 32(%r8)

.Lnext:
    inc     %rax
    cmp     %rbp, %rax
    jle     .Lloop

    add     $360, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
