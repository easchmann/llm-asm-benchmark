    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann,@function

/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64 ABI argument mapping:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 *
 * Register usage inside the loop:
 *   r15 = n
 *   r14 = f (loop counter)
 *   rbx = L pointer  (qp + 7*f)
 *   r12 = R pointer  (qm + 7*(f+1))
 *   r13 = F pointer  (flux + 5*f)
 *   rbp = shock pointer (&shock[f])
 *   r9  = hybrid flag
 *   xmm15 = tiny (kept resident for the whole function)
 *
 * Cell field offsets (bytes) from a cell base pointer:
 *   0 = DENS, 8 = VELX, 16 = VELY, 24 = VELZ, 32 = PRES, 40 = GAMC, 48 = RHOE
 */

    .equ O_cL, 0
    .equ O_cR, 8
    .equ O_SL, 16
    .equ O_SR, 24
    .equ O_UL0, 32
    .equ O_UL1, 40
    .equ O_UL2, 48
    .equ O_UL3, 56
    .equ O_UL4, 64
    .equ O_UR0, 72
    .equ O_UR1, 80
    .equ O_UR2, 88
    .equ O_UR3, 96
    .equ O_UR4, 104
    .equ O_FL0, 112
    .equ O_FL1, 120
    .equ O_FL2, 128
    .equ O_FL3, 136
    .equ O_FL4, 144
    .equ O_FR0, 152
    .equ O_FR1, 160
    .equ O_FR2, 168
    .equ O_FR3, 176
    .equ O_FR4, 184
    .equ O_qs, 192
    .equ O_nL, 200
    .equ O_dL, 208
    .equ O_nR, 216
    .equ O_dR, 224
    .equ O_ps, 232
    .equ FRAME_SIZE, 240

spark_riemann:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME_SIZE, %rsp

    mov     %rdi, %r15          /* n */
    xor     %r14, %r14          /* f = 0 */
    mov     %rdx, %rbx          /* L = qp */
    lea     56(%rsi), %r12      /* R = qm + 7 */
    mov     %r9, %r13           /* F = flux  (capture before r9 is reused) */
    mov     %rcx, %rbp          /* shock ptr = &shock[0] */
    mov     %r8, %r9            /* hybrid */
    movapd  %xmm0, %xmm15       /* tiny kept resident */

.Lloop:
    cmp     %r15, %r14
    jg      .Ldone

    /* ---- zero-flux guard condition ---- */
    movsd   (%rbx), %xmm0        /* rL */
    movsd   (%r12), %xmm1        /* rR */
    movsd   32(%rbx), %xmm2      /* pL */
    movsd   32(%r12), %xmm3      /* pR */
    pxor    %xmm4, %xmm4

    ucomisd %xmm15, %xmm0
    jae     .Lt1
    ucomisd %xmm4, %xmm0
    ja      .Lzero_flux
.Lt1:
    ucomisd %xmm15, %xmm1
    jae     .Lt2
    ucomisd %xmm4, %xmm1
    ja      .Lzero_flux
.Lt2:
    ucomisd %xmm15, %xmm2
    jae     .Lt3
    ucomisd %xmm4, %xmm2
    ja      .Lzero_flux
.Lt3:
    ucomisd %xmm15, %xmm3
    jae     .Lt4
    ucomisd %xmm4, %xmm3
    ja      .Lzero_flux
.Lt4:

    /* ---- cL, cR, SL, SR ---- */
    movsd   40(%rbx), %xmm0
    mulsd   32(%rbx), %xmm0
    divsd   (%rbx), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, O_cL(%rsp)

    movsd   40(%r12), %xmm1
    mulsd   32(%r12), %xmm1
    divsd   (%r12), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, O_cR(%rsp)

    movsd   8(%rbx), %xmm2
    subsd   %xmm0, %xmm2          /* uL-cL */
    movsd   8(%r12), %xmm3
    subsd   %xmm1, %xmm3          /* uR-cR */
    minsd   %xmm3, %xmm2
    movsd   %xmm2, O_SL(%rsp)

    movsd   8(%rbx), %xmm2
    addsd   %xmm0, %xmm2          /* uL+cL */
    movsd   8(%r12), %xmm3
    addsd   %xmm1, %xmm3          /* uR+cR */
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, O_SR(%rsp)

    /* ---- UL ---- */
    movsd   8(%rbx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rbx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rbx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0           /* u2L */
    mulsd   (%rbx), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   48(%rbx), %xmm0
    movsd   %xmm0, O_UL4(%rsp)

    movsd   (%rbx), %xmm0
    movsd   %xmm0, O_UL0(%rsp)
    mulsd   8(%rbx), %xmm0
    movsd   %xmm0, O_UL1(%rsp)

    movsd   (%rbx), %xmm0
    mulsd   16(%rbx), %xmm0
    movsd   %xmm0, O_UL2(%rsp)

    movsd   (%rbx), %xmm0
    mulsd   24(%rbx), %xmm0
    movsd   %xmm0, O_UL3(%rsp)

    /* ---- UR ---- */
    movsd   8(%r12), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%r12), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   48(%r12), %xmm0
    movsd   %xmm0, O_UR4(%rsp)

    movsd   (%r12), %xmm0
    movsd   %xmm0, O_UR0(%rsp)
    mulsd   8(%r12), %xmm0
    movsd   %xmm0, O_UR1(%rsp)

    movsd   (%r12), %xmm0
    mulsd   16(%r12), %xmm0
    movsd   %xmm0, O_UR2(%rsp)

    movsd   (%r12), %xmm0
    mulsd   24(%r12), %xmm0
    movsd   %xmm0, O_UR3(%rsp)

    /* ---- FL ---- */
    movsd   O_UL1(%rsp), %xmm0
    movsd   %xmm0, O_FL0(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   8(%rbx), %xmm1
    addsd   32(%rbx), %xmm1
    movsd   %xmm1, O_FL1(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   16(%rbx), %xmm1
    movsd   %xmm1, O_FL2(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   24(%rbx), %xmm1
    movsd   %xmm1, O_FL3(%rsp)

    movsd   O_UL4(%rsp), %xmm1
    addsd   32(%rbx), %xmm1
    mulsd   8(%rbx), %xmm1
    movsd   %xmm1, O_FL4(%rsp)

    /* ---- FR ---- */
    movsd   O_UR1(%rsp), %xmm0
    movsd   %xmm0, O_FR0(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   8(%r12), %xmm1
    addsd   32(%r12), %xmm1
    movsd   %xmm1, O_FR1(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   16(%r12), %xmm1
    movsd   %xmm1, O_FR2(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   24(%r12), %xmm1
    movsd   %xmm1, O_FR3(%rsp)

    movsd   O_UR4(%rsp), %xmm1
    addsd   32(%r12), %xmm1
    mulsd   8(%r12), %xmm1
    movsd   %xmm1, O_FR4(%rsp)

    /* ---- hybrid shock handling ---- */
    test    %r9, %r9
    jz      .Lstandard
    mov     (%rbp), %rax
    or      8(%rbp), %rax
    jz      .Lstandard

    pxor    %xmm4, %xmm4
    movsd   O_SL(%rsp), %xmm0
    ucomisd %xmm4, %xmm0
    ja      .Lhyb_FL
    movsd   O_SR(%rsp), %xmm0
    ucomisd %xmm4, %xmm0
    jb      .Lhyb_FR

    movsd   O_SR(%rsp), %xmm5
    movsd   O_SL(%rsp), %xmm6
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7           /* denom = SR-SL */
    movsd   %xmm5, %xmm8
    mulsd   %xmm6, %xmm8            /* prod = SR*SL */

    movsd   O_FL0(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   O_FR0(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   O_UR0(%rsp), %xmm1
    subsd   O_UL0(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 0(%r13)

    movsd   O_FL1(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   O_FR1(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   O_UR1(%rsp), %xmm1
    subsd   O_UL1(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 8(%r13)

    movsd   O_FL2(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   O_FR2(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   O_UR2(%rsp), %xmm1
    subsd   O_UL2(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%r13)

    movsd   O_FL3(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   O_FR3(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   O_UR3(%rsp), %xmm1
    subsd   O_UL3(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 24(%r13)

    movsd   O_FL4(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   O_FR4(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   O_UR4(%rsp), %xmm1
    subsd   O_UL4(%rsp), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 32(%r13)

    jmp     .Lnext

.Lstandard:
    pxor    %xmm4, %xmm4
    movsd   O_SL(%rsp), %xmm0
    ucomisd %xmm4, %xmm0
    jae     .Lhyb_FL

    /* qs numerator/denominator */
    movsd   O_SR(%rsp), %xmm0
    subsd   8(%r12), %xmm0          /* SR-uR */
    movsd   %xmm0, %xmm1
    mulsd   (%r12), %xmm1            /* rR*(SR-uR) */
    mulsd   8(%r12), %xmm0
    mulsd   (%r12), %xmm0             /* rR*uR*(SR-uR) */

    movsd   O_SL(%rsp), %xmm2
    subsd   8(%rbx), %xmm2          /* SL-uL */
    movsd   %xmm2, %xmm3
    mulsd   (%rbx), %xmm3            /* rL*(SL-uL) */
    mulsd   8(%rbx), %xmm2
    mulsd   (%rbx), %xmm2             /* rL*uL*(SL-uL) */

    subsd   %xmm2, %xmm0
    addsd   32(%rbx), %xmm0
    subsd   32(%r12), %xmm0

    subsd   %xmm3, %xmm1

    divsd   %xmm1, %xmm0            /* qs */
    movsd   %xmm0, O_qs(%rsp)

    movsd   O_SL(%rsp), %xmm1
    subsd   8(%rbx), %xmm1
    movsd   %xmm1, O_nL(%rsp)

    movsd   O_SL(%rsp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   %xmm2, O_dL(%rsp)

    movsd   O_SR(%rsp), %xmm3
    subsd   8(%r12), %xmm3
    movsd   %xmm3, O_nR(%rsp)

    movsd   O_SR(%rsp), %xmm4
    subsd   %xmm0, %xmm4
    movsd   %xmm4, O_dR(%rsp)

    movsd   %xmm0, %xmm5
    subsd   8(%rbx), %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   (%rbx), %xmm5
    addsd   32(%rbx), %xmm5
    movsd   %xmm5, O_ps(%rsp)

    pxor    %xmm6, %xmm6
    ucomisd %xmm6, %xmm0
    jae     .Lqs_pos
    movsd   O_SR(%rsp), %xmm0
    ucomisd %xmm6, %xmm0
    jae     .Lqs_neg_SR_pos
    jmp     .Lhyb_FR

.Lqs_pos:
    movsd   O_nL(%rsp), %xmm0
    divsd   O_dL(%rsp), %xmm0
    movsd   %xmm0, %xmm7

    movsd   O_UL0(%rsp), %xmm1
    mulsd   %xmm7, %xmm1

    movsd   O_qs(%rsp), %xmm2
    mulsd   %xmm1, %xmm2

    movsd   O_UL2(%rsp), %xmm3
    mulsd   %xmm7, %xmm3

    movsd   O_UL3(%rsp), %xmm4
    mulsd   %xmm7, %xmm4

    movsd   O_UL4(%rsp), %xmm5
    mulsd   %xmm7, %xmm5

    movsd   O_ps(%rsp), %xmm6
    mulsd   O_qs(%rsp), %xmm6
    movsd   32(%rbx), %xmm9
    mulsd   8(%rbx), %xmm9
    subsd   %xmm9, %xmm6
    divsd   O_dL(%rsp), %xmm6
    addsd   %xmm6, %xmm5

    movsd   O_SL(%rsp), %xmm6

    movsd   %xmm1, %xmm0
    subsd   O_UL0(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FL0(%rsp), %xmm0
    movsd   %xmm0, 0(%r13)

    movsd   %xmm2, %xmm0
    subsd   O_UL1(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FL1(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)

    movsd   %xmm3, %xmm0
    subsd   O_UL2(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FL2(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)

    movsd   %xmm4, %xmm0
    subsd   O_UL3(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FL3(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)

    movsd   %xmm5, %xmm0
    subsd   O_UL4(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FL4(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)

    jmp     .Lnext

.Lqs_neg_SR_pos:
    movsd   O_nR(%rsp), %xmm0
    divsd   O_dR(%rsp), %xmm0
    movsd   %xmm0, %xmm7

    movsd   O_UR0(%rsp), %xmm1
    mulsd   %xmm7, %xmm1

    movsd   O_qs(%rsp), %xmm2
    mulsd   %xmm1, %xmm2

    movsd   O_UR2(%rsp), %xmm3
    mulsd   %xmm7, %xmm3

    movsd   O_UR3(%rsp), %xmm4
    mulsd   %xmm7, %xmm4

    movsd   O_UR4(%rsp), %xmm5
    mulsd   %xmm7, %xmm5

    movsd   O_ps(%rsp), %xmm6
    mulsd   O_qs(%rsp), %xmm6
    movsd   32(%r12), %xmm9
    mulsd   8(%r12), %xmm9
    subsd   %xmm9, %xmm6
    divsd   O_dR(%rsp), %xmm6
    addsd   %xmm6, %xmm5

    movsd   O_SR(%rsp), %xmm6

    movsd   %xmm1, %xmm0
    subsd   O_UR0(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FR0(%rsp), %xmm0
    movsd   %xmm0, 0(%r13)

    movsd   %xmm2, %xmm0
    subsd   O_UR1(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FR1(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)

    movsd   %xmm3, %xmm0
    subsd   O_UR2(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FR2(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)

    movsd   %xmm4, %xmm0
    subsd   O_UR3(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FR3(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)

    movsd   %xmm5, %xmm0
    subsd   O_UR4(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   O_FR4(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)

    jmp     .Lnext

.Lhyb_FL:
    movsd   O_FL0(%rsp), %xmm0
    movsd   %xmm0, 0(%r13)
    movsd   O_FL1(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)
    movsd   O_FL2(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)
    movsd   O_FL3(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)
    movsd   O_FL4(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .Lnext

.Lhyb_FR:
    movsd   O_FR0(%rsp), %xmm0
    movsd   %xmm0, 0(%r13)
    movsd   O_FR1(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)
    movsd   O_FR2(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)
    movsd   O_FR3(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)
    movsd   O_FR4(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .Lnext

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r13)
    movsd   %xmm0, 8(%r13)
    movsd   %xmm0, 16(%r13)
    movsd   %xmm0, 24(%r13)
    movsd   %xmm0, 32(%r13)
    jmp     .Lnext

.Lnext:
    add     $56, %rbx
    add     $56, %r12
    add     $40, %r13
    add     $8, %rbp
    add     $1, %r14
    jmp     .Lloop

.Ldone:
    add     $FRAME_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann
