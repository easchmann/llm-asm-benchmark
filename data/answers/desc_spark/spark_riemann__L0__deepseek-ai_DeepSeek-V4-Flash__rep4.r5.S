    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* Constants */
#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/* Stack layout (all offsets from %rbp) */
#define LOCAL_SIZE 256
#define TINY_OFF   -8
#define SL_OFF     -16
#define SR_OFF     -24
#define QS_OFF     -32
#define PS_OFF     -40
#define UL_OFF     -80
#define UR_OFF     -120
#define FL_OFF     -160
#define FR_OFF     -200
#define US_OFF     -240

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $LOCAL_SIZE, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* qm */
    movq    %rdx, %r14          /* qp */
    movq    %rcx, %r15          /* shock */
    movq    %r8, %rbx           /* hybrid */
    movsd   %xmm0, TINY_OFF(%rbp)
    movq    16(%rbp), %r10      /* flux */

    movsd   TINY_OFF(%rbp), %xmm15

    xorl    %r11d, %r11d        /* f = 0 */

.Lloop:
    cmpq    %r12, %r11
    jg      .Ldone

    /* L = qp + 7*f, R = qm + 7*(f+1), F = flux + 5*f */
    movq    %r11, %rax
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %r8   /* L */
    leaq    7(%rax), %rdx
    leaq    (%r13,%rdx,8), %r9   /* R */
    movq    %r11, %rax
    imulq   $5, %rax, %rax
    leaq    (%r10,%rax,8), %rcx  /* F */

    /* Load L and R values */
    movsd   (%r8), %xmm0         /* rL */
    movsd   8(%r8), %xmm1        /* uL */
    movsd   32(%r8), %xmm2       /* pL */
    movsd   (%r9), %xmm3         /* rR */
    movsd   8(%r9), %xmm4        /* uR */
    movsd   32(%r9), %xmm5       /* pR */

    /* Tiny check: any of rL,rR,pL,pR < tiny and > 0 */
    xorpd   %xmm14, %xmm14
    movapd  %xmm0, %xmm6
    cmpltpd %xmm15, %xmm6
    cmpnltpd %xmm14, %xmm6
    movapd  %xmm3, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm6, %xmm7
    movmskpd %xmm7, %eax
    testl   %eax, %eax
    jz      .Lnot_tiny

    /* Zero flux */
    xorpd   %xmm6, %xmm6
    movups  %xmm6, (%rcx)
    movsd   %xmm6, 32(%rcx)
    jmp     .Lnext

.Lnot_tiny:
    /* cL = sqrt(L[GAMC]*pL/rL) */
    movsd   40(%r8), %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6         /* cL */

    /* cR = sqrt(R[GAMC]*pR/rR) */
    movsd   40(%r9), %xmm7
    mulsd   %xmm5, %xmm7
    divsd   %xmm3, %xmm7
    sqrtsd  %xmm7, %xmm7         /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   %xmm1, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm4, %xmm9
    subsd   %xmm7, %xmm9
    minsd   %xmm9, %xmm8         /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   %xmm1, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm4, %xmm11
    addsd   %xmm7, %xmm11
    maxsd   %xmm11, %xmm10       /* SR */

    movsd   %xmm8, SL_OFF(%rbp)
    movsd   %xmm10, SR_OFF(%rbp)

    /* u2L = vx^2+vy^2+vz^2 */
    movsd   8(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%r8), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%r8), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6         /* u2L */

    /* u2R */
    movsd   8(%r9), %xmm7
    mulsd   %xmm7, %xmm7
    movsd   16(%r9), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm7
    movsd   24(%r9), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm7         /* u2R */

    /* Build UL */
    movsd   %xmm0, UL_OFF(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   8(%r8), %xmm11
    movsd   %xmm11, UL_OFF+8(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   16(%r8), %xmm11
    movsd   %xmm11, UL_OFF+16(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   24(%r8), %xmm11
    movsd   %xmm11, UL_OFF+24(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   %xmm6, %xmm11
    mulsd   .Lhalf(%rip), %xmm11
    addsd   48(%r8), %xmm11
    movsd   %xmm11, UL_OFF+32(%rbp)

    /* Build UR */
    movsd   %xmm3, UR_OFF(%rbp)
    movsd   %xmm3, %xmm11
    mulsd   8(%r9), %xmm11
    movsd   %xmm11, UR_OFF+8(%rbp)
    movsd   %xmm3, %xmm11
    mulsd   16(%r9), %xmm11
    movsd   %xmm11, UR_OFF+16(%rbp)
    movsd   %xmm3, %xmm11
    mulsd   24(%r9), %xmm11
    movsd   %xmm11, UR_OFF+24(%rbp)
    movsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   .Lhalf(%rip), %xmm11
    addsd   48(%r9), %xmm11
    movsd   %xmm11, UR_OFF+32(%rbp)

    /* Build FL */
    movsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, FL_OFF(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm2, %xmm12
    movsd   %xmm12, FL_OFF+8(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   16(%r8), %xmm12
    movsd   %xmm12, FL_OFF+16(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   24(%r8), %xmm12
    movsd   %xmm12, FL_OFF+24(%rbp)
    movsd   UL_OFF+32(%rbp), %xmm12
    addsd   %xmm2, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, FL_OFF+32(%rbp)

    /* Build FR */
    movsd   %xmm3, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   %xmm11, FR_OFF(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm5, %xmm12
    movsd   %xmm12, FR_OFF+8(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   16(%r9), %xmm12
    movsd   %xmm12, FR_OFF+16(%rbp)
    movsd   %xmm11, %xmm12
    mulsd   24(%r9), %xmm12
    movsd   %xmm12, FR_OFF+24(%rbp)
    movsd   UR_OFF+32(%rbp), %xmm12
    addsd   %xmm5, %xmm12
    mulsd   %xmm4, %xmm12
    movsd   %xmm12, FR_OFF+32(%rbp)

    /* Hybrid check */
    testq   %rbx, %rbx
    jz      .Lnot_hybrid

    movq    (%r15,%r11,8), %rax
    movq    8(%r15,%r11,8), %rdx
    orq     %rdx, %rax
    testq   %rax, %rax
    jz      .Lnot_hybrid

    /* Hybrid: SL > 0? */
    xorpd   %xmm0, %xmm0
    movsd   SL_OFF(%rbp), %xmm8
    cmpnltsd %xmm0, %xmm8
    movmskpd %xmm8, %eax
    testl   %eax, %eax
    jnz     .Luse_FL

    /* SR < 0? */
    movsd   SR_OFF(%rbp), %xmm10
    cmpltsd %xmm0, %xmm10
    movmskpd %xmm10, %eax
    testl   %eax, %eax
    jnz     .Luse_FR

    /* Hybrid: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   SR_OFF(%rbp), %xmm0
    subsd   SL_OFF(%rbp), %xmm0
    movsd   %xmm0, QS_OFF(%rbp)   /* temporary store */

    xorl    %eax, %eax
.Lhybrid_loop:
    movsd   FL_OFF(%rbp,%rax), %xmm1
    movsd   FR_OFF(%rbp,%rax), %xmm2
    movsd   UR_OFF(%rbp,%rax), %xmm3
    movsd   UL_OFF(%rbp,%rax), %xmm4

    movsd   SR_OFF(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SL_OFF(%rbp), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    movsd   SR_OFF(%rbp), %xmm6
    mulsd   SL_OFF(%rbp), %xmm6
    subsd   %xmm4, %xmm3
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   QS_OFF(%rbp), %xmm5
    movsd   %xmm5, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lhybrid_loop
    jmp     .Lnext

.Luse_FL:
    movups  FL_OFF(%rbp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FL_OFF+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Luse_FR:
    movups  FR_OFF(%rbp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FR_OFF+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lnot_hybrid:
    /* SL >= 0? */
    xorpd   %xmm0, %xmm0
    movsd   SL_OFF(%rbp), %xmm8
    cmpnltsd %xmm0, %xmm8
    movmskpd %xmm8, %eax
    testl   %eax, %eax
    jnz     .Luse_FL

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) /
                   (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   SR_OFF(%rbp), %xmm0
    subsd   8(%r9), %xmm0        /* SR-uR */
    mulsd   %xmm3, %xmm0
    mulsd   8(%r9), %xmm0
    movsd   %xmm0, -48(%rbp)

    movsd   SL_OFF(%rbp), %xmm1
    subsd   8(%r8), %xmm1        /* SL-uL */
    mulsd   %xmm0, %xmm1         /* dummy, but we need rL*... */
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   8(%r8), %xmm2
    movsd   %xmm2, -56(%rbp)

    movsd   -48(%rbp), %xmm0
    subsd   -56(%rbp), %xmm0
    addsd   32(%r8), %xmm0
    subsd   32(%r9), %xmm0
    movsd   %xmm0, -64(%rbp)

    movsd   SR_OFF(%rbp), %xmm0
    subsd   8(%r9), %xmm0
    mulsd   (%r9), %xmm0
    movsd   %xmm0, -72(%rbp)

    movsd   SL_OFF(%rbp), %xmm0
    subsd   8(%r8), %xmm0
    mulsd   (%r8), %xmm0
    movsd   %xmm0, -80(%rbp)

    movsd   -72(%rbp), %xmm0
    subsd   -80(%rbp), %xmm0
    movsd   %xmm0, -88(%rbp)

    movsd   -64(%rbp), %xmm0
    divsd   -88(%rbp), %xmm0
    movsd   %xmm0, QS_OFF(%rbp)   /* qs */

    /* ps = rL * (SL-uL) * (qs-uL) + pL */
    movsd   SL_OFF(%rbp), %xmm1
    subsd   8(%r8), %xmm1
    movsd   QS_OFF(%rbp), %xmm2
    subsd   8(%r8), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   (%r8), %xmm2
    addsd   32(%r8), %xmm2
    movsd   %xmm2, PS_OFF(%rbp)   /* ps */

    /* Branch on qs */
    xorpd   %xmm0, %xmm0
    movsd   QS_OFF(%rbp), %xmm1
    cmpnltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl   %eax, %eax
    jnz     .Lcase_qs_pos

    /* SR >= 0? */
    movsd   SR_OFF(%rbp), %xmm1
    cmpnltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    testl   %eax, %eax
    jnz     .Lcase_qs_neg_SR_pos

    /* SR < 0: F = FR */
    movups  FR_OFF(%rbp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FR_OFF+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lcase_qs_pos:
    /* S = SL, U = UL, FF = FL */
    movsd   SL_OFF(%rbp), %xmm0
    movsd   %xmm0, -96(%rbp)

    movsd   SL_OFF(%rbp), %xmm1
    subsd   8(%r8), %xmm1        /* nL */
    movsd   SL_OFF(%rbp), %xmm2
    subsd   QS_OFF(%rbp), %xmm2  /* dL */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3         /* nL/dL */

    movsd   UL_OFF(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF(%rbp)
    movsd   %xmm4, %xmm5
    mulsd   QS_OFF(%rbp), %xmm5
    movsd   %xmm5, US_OFF+8(%rbp)
    movsd   UL_OFF+16(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+16(%rbp)
    movsd   UL_OFF+24(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+24(%rbp)
    movsd   UL_OFF+32(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   PS_OFF(%rbp), %xmm5
    mulsd   QS_OFF(%rbp), %xmm5
    movsd   32(%r8), %xmm6
    mulsd   8(%r8), %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, US_OFF+32(%rbp)

    movsd   -96(%rbp), %xmm0
    xorl    %eax, %eax
.Lcase_qs_pos_loop:
    movsd   FL_OFF(%rbp,%rax), %xmm1
    movsd   US_OFF(%rbp,%rax), %xmm2
    movsd   UL_OFF(%rbp,%rax), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lcase_qs_pos_loop
    jmp     .Lnext

.Lcase_qs_neg_SR_pos:
    /* S = SR, U = UR, FF = FR */
    movsd   SR_OFF(%rbp), %xmm0
    movsd   %xmm0, -96(%rbp)

    movsd   SR_OFF(%rbp), %xmm1
    subsd   8(%r9), %xmm1        /* nR */
    movsd   SR_OFF(%rbp), %xmm2
    subsd   QS_OFF(%rbp), %xmm2  /* dR */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3         /* nR/dR */

    movsd   UR_OFF(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF(%rbp)
    movsd   %xmm4, %xmm5
    mulsd   QS_OFF(%rbp), %xmm5
    movsd   %xmm5, US_OFF+8(%rbp)
    movsd   UR_OFF+16(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+16(%rbp)
    movsd   UR_OFF+24(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+24(%rbp)
    movsd   UR_OFF+32(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   PS_OFF(%rbp), %xmm5
    mulsd   QS_OFF(%rbp), %xmm5
    movsd   32(%r9), %xmm6
    mulsd   8(%r9), %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, US_OFF+32(%rbp)

    movsd   -96(%rbp), %xmm0
    xorl    %eax, %eax
.Lcase_qs_neg_SR_pos_loop:
    movsd   FR_OFF(%rbp,%rax), %xmm1
    movsd   US_OFF(%rbp,%rax), %xmm2
    movsd   UR_OFF(%rbp,%rax), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lcase_qs_neg_SR_pos_loop
    jmp     .Lnext

.Lnext:
    incq    %r11
    cmpq    %r12, %r11
    jle     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .section .rodata
.Lhalf:
    .double 0.5
    .text
.size spark_riemann, .-spark_riemann
