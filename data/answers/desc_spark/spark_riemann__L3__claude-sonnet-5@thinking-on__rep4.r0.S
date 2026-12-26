/* x86-64 / SysV AT&T-syntax implementation of spark_riemann
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * Integer/pointer args:  n=rdi, qm=rsi, qp=rdx, shock=rcx, hybrid=r8, flux=r9
 * Float arg:              tiny=xmm0
 */

    .section .rodata
    .align 8
.Lconst_half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .equ OFF_UL, 0
    .equ OFF_UR, 40
    .equ OFF_FL, 80
    .equ OFF_FR, 120
    .equ OFF_EL, 160
    .equ OFF_ER, 168
    .equ OFF_CL, 176
    .equ OFF_CR, 184
    .equ OFF_SL, 192
    .equ OFF_SR, 200
    .equ OFF_QS, 208
    .equ OFF_PS, 216
    .equ FRAME_SIZE, 224

    .macro COMBINE Uoff, Foff, Soff, off
    subsd \Uoff+\off(%rsp), %xmm0
    mulsd \Soff(%rsp), %xmm0
    addsd \Foff+\off(%rsp), %xmm0
    movsd %xmm0, \off(%rbx)
    .endm

    .macro HLLE_COMP off
    movsd OFF_FL+\off(%rsp), %xmm0
    mulsd OFF_SR(%rsp), %xmm0
    movsd OFF_FR+\off(%rsp), %xmm1
    mulsd OFF_SL(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_UR+\off(%rsp), %xmm1
    subsd OFF_UL+\off(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, \off(%rbx)
    .endm

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $FRAME_SIZE, %rsp

    movapd %xmm0, %xmm15        /* tiny  (persistent) */
    xorpd  %xmm4, %xmm4          /* 0.0   (persistent) */
    movsd  .Lconst_half(%rip), %xmm3   /* 0.5 (persistent) */

    mov  %rdi, %r12
    inc  %r12                    /* number of faces = n+1 */
    mov  %rdx, %r13               /* left-state base pointer  = qp        */
    mov  %rsi, %r14
    add  $56, %r14                 /* right-state base pointer = qm+56   */
    mov  %rcx, %r15               /* shock pointer (left flag at f)       */
    mov  %r9,  %rbx               /* flux pointer                        */
    /* %r8 already holds hybrid, kept unmodified throughout */

.Lloop:
    test %r12, %r12
    jz   .Ldone

    /* ---- zero-flux check ---- */
    xor  %r10d, %r10d

    movsd (%r13), %xmm0
    comisd %xmm4, %xmm0
    jbe  .Lzc1
    comisd %xmm15, %xmm0
    jae  .Lzc1
    mov  $1, %r10d
.Lzc1:
    movsd (%r14), %xmm0
    comisd %xmm4, %xmm0
    jbe  .Lzc2
    comisd %xmm15, %xmm0
    jae  .Lzc2
    mov  $1, %r10d
.Lzc2:
    movsd 32(%r13), %xmm0
    comisd %xmm4, %xmm0
    jbe  .Lzc3
    comisd %xmm15, %xmm0
    jae  .Lzc3
    mov  $1, %r10d
.Lzc3:
    movsd 32(%r14), %xmm0
    comisd %xmm4, %xmm0
    jbe  .Lzc4
    comisd %xmm15, %xmm0
    jae  .Lzc4
    mov  $1, %r10d
.Lzc4:
    test %r10d, %r10d
    jnz  .Lzero

    /* ---- sound speeds ---- */
    movsd 40(%r13), %xmm0
    mulsd 32(%r13), %xmm0
    divsd (%r13), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_CL(%rsp)

    movsd 40(%r14), %xmm0
    mulsd 32(%r14), %xmm0
    divsd (%r14), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_CR(%rsp)

    /* ---- EL ---- */
    movsd 8(%r13), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r13), %xmm0
    mulsd %xmm3, %xmm0
    addsd 48(%r13), %xmm0
    movsd %xmm0, OFF_EL(%rsp)

    /* ---- ER ---- */
    movsd 8(%r14), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r14), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r14), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r14), %xmm0
    mulsd %xmm3, %xmm0
    addsd 48(%r14), %xmm0
    movsd %xmm0, OFF_ER(%rsp)

    /* ---- UL ---- */
    movsd (%r13), %xmm0
    movsd %xmm0, OFF_UL(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r13), %xmm1
    movsd %xmm1, OFF_UL+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r13), %xmm1
    movsd %xmm1, OFF_UL+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r13), %xmm1
    movsd %xmm1, OFF_UL+24(%rsp)
    movsd OFF_EL(%rsp), %xmm1
    movsd %xmm1, OFF_UL+32(%rsp)

    /* ---- UR ---- */
    movsd (%r14), %xmm0
    movsd %xmm0, OFF_UR(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r14), %xmm1
    movsd %xmm1, OFF_UR+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r14), %xmm1
    movsd %xmm1, OFF_UR+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r14), %xmm1
    movsd %xmm1, OFF_UR+24(%rsp)
    movsd OFF_ER(%rsp), %xmm1
    movsd %xmm1, OFF_UR+32(%rsp)

    /* ---- FL ---- */
    movsd OFF_UL+8(%rsp), %xmm0
    movsd %xmm0, OFF_FL(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r13), %xmm1
    addsd 32(%r13), %xmm1
    movsd %xmm1, OFF_FL+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r13), %xmm1
    movsd %xmm1, OFF_FL+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r13), %xmm1
    movsd %xmm1, OFF_FL+24(%rsp)
    movsd OFF_EL(%rsp), %xmm1
    addsd 32(%r13), %xmm1
    mulsd 8(%r13), %xmm1
    movsd %xmm1, OFF_FL+32(%rsp)

    /* ---- FR ---- */
    movsd OFF_UR+8(%rsp), %xmm0
    movsd %xmm0, OFF_FR(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r14), %xmm1
    addsd 32(%r14), %xmm1
    movsd %xmm1, OFF_FR+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r14), %xmm1
    movsd %xmm1, OFF_FR+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r14), %xmm1
    movsd %xmm1, OFF_FR+24(%rsp)
    movsd OFF_ER(%rsp), %xmm1
    addsd 32(%r14), %xmm1
    mulsd 8(%r14), %xmm1
    movsd %xmm1, OFF_FR+32(%rsp)

    /* ---- SL, SR ---- */
    movsd 8(%r13), %xmm0
    subsd OFF_CL(%rsp), %xmm0
    movsd 8(%r14), %xmm1
    subsd OFF_CR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_SL(%rsp)

    movsd 8(%r13), %xmm0
    addsd OFF_CL(%rsp), %xmm0
    movsd 8(%r14), %xmm1
    addsd OFF_CR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_SR(%rsp)

    /* ---- hybrid/shock decision ---- */
    test %r8, %r8
    je   .Lhllc
    mov  (%r15), %r11
    or   8(%r15), %r11
    test %r11, %r11
    jnz  .Lhlle

.Lhllc:
    movsd OFF_SL(%rsp), %xmm0
    comisd %xmm4, %xmm0
    jae  .Lcopy_FL

    /* qs, ps */
    movsd 8(%r14), %xmm0
    movsd OFF_SR(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd (%r14), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5

    movsd 8(%r13), %xmm0
    movsd OFF_SL(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd (%r13), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm0, %xmm7

    subsd %xmm7, %xmm5
    addsd 32(%r13), %xmm5
    subsd 32(%r14), %xmm5

    subsd %xmm6, %xmm2

    divsd %xmm2, %xmm5
    movsd %xmm5, OFF_QS(%rsp)

    movsd %xmm5, %xmm0
    subsd 8(%r13), %xmm0
    mulsd %xmm6, %xmm0
    addsd 32(%r13), %xmm0
    movsd %xmm0, OFF_PS(%rsp)

    movsd OFF_QS(%rsp), %xmm0
    comisd %xmm4, %xmm0
    jae  .Lhllc_star_left
    movsd OFF_SR(%rsp), %xmm0
    comisd %xmm4, %xmm0
    jae  .Lhllc_star_right
    jmp  .Lcopy_FR

.Lhlle:
    movsd OFF_SL(%rsp), %xmm0
    comisd %xmm4, %xmm0
    ja   .Lcopy_FL
    movsd OFF_SR(%rsp), %xmm0
    comisd %xmm4, %xmm0
    jb   .Lcopy_FR

    movsd OFF_SR(%rsp), %xmm5
    subsd OFF_SL(%rsp), %xmm5
    movsd OFF_SR(%rsp), %xmm6
    mulsd OFF_SL(%rsp), %xmm6

    HLLE_COMP 0
    HLLE_COMP 8
    HLLE_COMP 16
    HLLE_COMP 24
    HLLE_COMP 32
    jmp .Lnext

.Lcopy_FL:
    movsd OFF_FL(%rsp), %xmm0
    movsd %xmm0, (%rbx)
    movsd OFF_FL+8(%rsp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd OFF_FL+16(%rsp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd OFF_FL+24(%rsp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd OFF_FL+32(%rsp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lnext

.Lcopy_FR:
    movsd OFF_FR(%rsp), %xmm0
    movsd %xmm0, (%rbx)
    movsd OFF_FR+8(%rsp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd OFF_FR+16(%rsp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd OFF_FR+24(%rsp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd OFF_FR+32(%rsp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lnext

.Lhllc_star_left:
    movsd OFF_SL(%rsp), %xmm0
    movsd %xmm0, %xmm1
    subsd 8(%r13), %xmm1
    subsd OFF_QS(%rsp), %xmm0
    movsd %xmm0, %xmm2
    divsd %xmm0, %xmm1

    movsd OFF_PS(%rsp), %xmm5
    mulsd OFF_QS(%rsp), %xmm5
    movsd 32(%r13), %xmm6
    mulsd 8(%r13), %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm2, %xmm5

    movsd (%r13), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm6
    COMBINE OFF_UL, OFF_FL, OFF_SL, 0

    movsd %xmm6, %xmm0
    mulsd OFF_QS(%rsp), %xmm0
    COMBINE OFF_UL, OFF_FL, OFF_SL, 8

    movsd 16(%r13), %xmm0
    mulsd %xmm6, %xmm0
    COMBINE OFF_UL, OFF_FL, OFF_SL, 16

    movsd 24(%r13), %xmm0
    mulsd %xmm6, %xmm0
    COMBINE OFF_UL, OFF_FL, OFF_SL, 24

    movsd OFF_EL(%rsp), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    COMBINE OFF_UL, OFF_FL, OFF_SL, 32

    jmp .Lnext

.Lhllc_star_right:
    movsd OFF_SR(%rsp), %xmm0
    movsd %xmm0, %xmm1
    subsd 8(%r14), %xmm1
    subsd OFF_QS(%rsp), %xmm0
    movsd %xmm0, %xmm2
    divsd %xmm0, %xmm1

    movsd OFF_PS(%rsp), %xmm5
    mulsd OFF_QS(%rsp), %xmm5
    movsd 32(%r14), %xmm6
    mulsd 8(%r14), %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm2, %xmm5

    movsd (%r14), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm6
    COMBINE OFF_UR, OFF_FR, OFF_SR, 0

    movsd %xmm6, %xmm0
    mulsd OFF_QS(%rsp), %xmm0
    COMBINE OFF_UR, OFF_FR, OFF_SR, 8

    movsd 16(%r14), %xmm0
    mulsd %xmm6, %xmm0
    COMBINE OFF_UR, OFF_FR, OFF_SR, 16

    movsd 24(%r14), %xmm0
    mulsd %xmm6, %xmm0
    COMBINE OFF_UR, OFF_FR, OFF_SR, 24

    movsd OFF_ER(%rsp), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    COMBINE OFF_UR, OFF_FR, OFF_SR, 32

    jmp .Lnext

.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)

.Lnext:
    add $56, %r13
    add $56, %r14
    add $8, %r15
    add $40, %rbx
    dec %r12
    jmp .Lloop

.Ldone:
    add  $FRAME_SIZE, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size spark_riemann, . - spark_riemann
