/* x86-64 GNU assembler (AT&T syntax) implementation of spark_riemann */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .equ off_rL, 0
    .equ off_uL, 8
    .equ off_pL, 16
    .equ off_rR, 24
    .equ off_uR, 32
    .equ off_pR, 40
    .equ off_cL, 48
    .equ off_cR, 56
    .equ off_SL, 64
    .equ off_SR, 72
    .equ off_qs, 80
    .equ off_ps, 88
    .equ off_nL, 96
    .equ off_dL, 104
    .equ off_nR, 112
    .equ off_dR, 120
    .equ off_UL, 136
    .equ off_UR, 176
    .equ off_FL, 216
    .equ off_FR, 256
    .equ off_US, 296
    .equ FRAME_SIZE, 352

    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    /* rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME_SIZE, %rsp

    movapd %xmm0, %xmm15     /* xmm15 = tiny (kept for whole function) */
    pxor %xmm14, %xmm14      /* xmm14 = 0.0 (kept for whole function)  */

    mov %rdx, %rbx           /* rbx = L pointer (qp + 7*f)             */
    lea 56(%rsi), %r12       /* r12 = R pointer (qm + 7*(f+1))         */
    mov %r9, %r13            /* r13 = F pointer (flux + 5*f)           */
    mov %rcx, %r14           /* r14 = shock pointer (shock + f)        */
    lea 1(%rdi), %r15        /* r15 = loop count = n+1                 */
    /* r8 already holds hybrid */

.Lloop:
    test %r15, %r15
    jz .Ldone

    movsd (%rbx), %xmm0
    movsd %xmm0, off_rL(%rsp)
    movsd 8(%rbx), %xmm1
    movsd %xmm1, off_uL(%rsp)
    movsd 32(%rbx), %xmm2
    movsd %xmm2, off_pL(%rsp)
    movsd (%r12), %xmm3
    movsd %xmm3, off_rR(%rsp)
    movsd 8(%r12), %xmm4
    movsd %xmm4, off_uR(%rsp)
    movsd 32(%r12), %xmm5
    movsd %xmm5, off_pR(%rsp)

    comisd %xmm15, %xmm0
    jae .Lchk_rR
    comisd %xmm14, %xmm0
    ja .Lzero
.Lchk_rR:
    comisd %xmm15, %xmm3
    jae .Lchk_pL
    comisd %xmm14, %xmm3
    ja .Lzero
.Lchk_pL:
    comisd %xmm15, %xmm2
    jae .Lchk_pR
    comisd %xmm14, %xmm2
    ja .Lzero
.Lchk_pR:
    comisd %xmm15, %xmm5
    jae .Lafter_tiny
    comisd %xmm14, %xmm5
    ja .Lzero
.Lafter_tiny:

    movsd 40(%rbx), %xmm0
    mulsd off_pL(%rsp), %xmm0
    divsd off_rL(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, off_cL(%rsp)

    movsd 40(%r12), %xmm0
    mulsd off_pR(%rsp), %xmm0
    divsd off_rR(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, off_cR(%rsp)

    movsd off_uL(%rsp), %xmm0
    subsd off_cL(%rsp), %xmm0
    movsd off_uR(%rsp), %xmm1
    subsd off_cR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, off_SL(%rsp)

    movsd off_uL(%rsp), %xmm0
    addsd off_cL(%rsp), %xmm0
    movsd off_uR(%rsp), %xmm1
    addsd off_cR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, off_SR(%rsp)

    movsd off_rL(%rsp), %xmm0
    movsd %xmm0, off_UL(%rsp)
    movsd off_uL(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UL+8(%rsp)
    movsd 16(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UL+16(%rsp)
    movsd 24(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UL+24(%rsp)

    movsd off_uL(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd off_rL(%rsp), %xmm1
    movsd .Lhalf(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%rbx), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, off_UL+32(%rsp)

    movsd off_rR(%rsp), %xmm0
    movsd %xmm0, off_UR(%rsp)
    movsd off_uR(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UR+8(%rsp)
    movsd 16(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UR+16(%rsp)
    movsd 24(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_UR+24(%rsp)

    movsd off_uR(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd off_rR(%rsp), %xmm1
    movsd .Lhalf(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%r12), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, off_UR+32(%rsp)

    movsd off_UL+8(%rsp), %xmm0
    movsd %xmm0, off_FL(%rsp)
    movsd off_uL(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd off_pL(%rsp), %xmm1
    movsd %xmm1, off_FL+8(%rsp)
    movsd 16(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_FL+16(%rsp)
    movsd 24(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_FL+24(%rsp)
    movsd off_UL+32(%rsp), %xmm1
    addsd off_pL(%rsp), %xmm1
    mulsd off_uL(%rsp), %xmm1
    movsd %xmm1, off_FL+32(%rsp)

    movsd off_UR+8(%rsp), %xmm0
    movsd %xmm0, off_FR(%rsp)
    movsd off_uR(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd off_pR(%rsp), %xmm1
    movsd %xmm1, off_FR+8(%rsp)
    movsd 16(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_FR+16(%rsp)
    movsd 24(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_FR+24(%rsp)
    movsd off_UR+32(%rsp), %xmm1
    addsd off_pR(%rsp), %xmm1
    mulsd off_uR(%rsp), %xmm1
    movsd %xmm1, off_FR+32(%rsp)

    test %r8, %r8
    jz .Lno_shock
    mov (%r14), %rax
    or 8(%r14), %rax
    test %rax, %rax
    jz .Lno_shock

    movsd off_SL(%rsp), %xmm0
    comisd %xmm14, %xmm0
    ja .Lcopy_FL
    movsd off_SR(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jb .Lcopy_FR
    jmp .Lshock_hll

.Lno_shock:
    movsd off_SL(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lcopy_FL

    movsd off_SR(%rsp), %xmm0
    subsd off_uR(%rsp), %xmm0
    movsd %xmm0, off_nR(%rsp)
    movsd off_rR(%rsp), %xmm1
    mulsd off_uR(%rsp), %xmm1
    mulsd %xmm0, %xmm1

    movsd off_SL(%rsp), %xmm2
    subsd off_uL(%rsp), %xmm2
    movsd %xmm2, off_nL(%rsp)
    movsd off_rL(%rsp), %xmm3
    mulsd off_uL(%rsp), %xmm3
    mulsd %xmm2, %xmm3

    subsd %xmm3, %xmm1
    movsd off_pL(%rsp), %xmm4
    subsd off_pR(%rsp), %xmm4
    addsd %xmm4, %xmm1

    movsd off_rR(%rsp), %xmm0
    mulsd off_nR(%rsp), %xmm0
    movsd off_rL(%rsp), %xmm2
    mulsd off_nL(%rsp), %xmm2
    subsd %xmm2, %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, off_qs(%rsp)

    movsd off_SL(%rsp), %xmm0
    subsd off_qs(%rsp), %xmm0
    movsd %xmm0, off_dL(%rsp)
    movsd off_SR(%rsp), %xmm0
    subsd off_qs(%rsp), %xmm0
    movsd %xmm0, off_dR(%rsp)

    movsd off_qs(%rsp), %xmm0
    subsd off_uL(%rsp), %xmm0
    mulsd off_nL(%rsp), %xmm0
    mulsd off_rL(%rsp), %xmm0
    addsd off_pL(%rsp), %xmm0
    movsd %xmm0, off_ps(%rsp)

    movsd off_qs(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lstar_left

    movsd off_SR(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jae .Lstar_right
    jmp .Lcopy_FR

.Lstar_left:
    movsd off_nL(%rsp), %xmm8
    divsd off_dL(%rsp), %xmm8
    movsd off_UL(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US(%rsp)
    movsd off_qs(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_US+8(%rsp)
    movsd off_UL+16(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US+16(%rsp)
    movsd off_UL+24(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US+24(%rsp)
    movsd off_UL+32(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_ps(%rsp), %xmm1
    mulsd off_qs(%rsp), %xmm1
    movsd off_pL(%rsp), %xmm2
    mulsd off_uL(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd off_dL(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, off_US+32(%rsp)

    movsd off_SL(%rsp), %xmm9
    movsd off_US(%rsp), %xmm0
    subsd off_UL(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FL(%rsp), %xmm0
    movsd %xmm0, (%r13)
    movsd off_US+8(%rsp), %xmm0
    subsd off_UL+8(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FL+8(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd off_US+16(%rsp), %xmm0
    subsd off_UL+16(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FL+16(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd off_US+24(%rsp), %xmm0
    subsd off_UL+24(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FL+24(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd off_US+32(%rsp), %xmm0
    subsd off_UL+32(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FL+32(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lstar_right:
    movsd off_nR(%rsp), %xmm8
    divsd off_dR(%rsp), %xmm8
    movsd off_UR(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US(%rsp)
    movsd off_qs(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, off_US+8(%rsp)
    movsd off_UR+16(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US+16(%rsp)
    movsd off_UR+24(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, off_US+24(%rsp)
    movsd off_UR+32(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_ps(%rsp), %xmm1
    mulsd off_qs(%rsp), %xmm1
    movsd off_pR(%rsp), %xmm2
    mulsd off_uR(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd off_dR(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, off_US+32(%rsp)

    movsd off_SR(%rsp), %xmm9
    movsd off_US(%rsp), %xmm0
    subsd off_UR(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FR(%rsp), %xmm0
    movsd %xmm0, (%r13)
    movsd off_US+8(%rsp), %xmm0
    subsd off_UR+8(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FR+8(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd off_US+16(%rsp), %xmm0
    subsd off_UR+16(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FR+16(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd off_US+24(%rsp), %xmm0
    subsd off_UR+24(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FR+24(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd off_US+32(%rsp), %xmm0
    subsd off_UR+32(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    addsd off_FR+32(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lshock_hll:
    movsd off_SR(%rsp), %xmm8
    movsd off_SL(%rsp), %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm9, %xmm11

    movsd off_FL(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_FR(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd off_UR(%rsp), %xmm2
    subsd off_UL(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, (%r13)

    movsd off_FL+8(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_FR+8(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd off_UR+8(%rsp), %xmm2
    subsd off_UL+8(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 8(%r13)

    movsd off_FL+16(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_FR+16(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd off_UR+16(%rsp), %xmm2
    subsd off_UL+16(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 16(%r13)

    movsd off_FL+24(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_FR+24(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd off_UR+24(%rsp), %xmm2
    subsd off_UL+24(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 24(%r13)

    movsd off_FL+32(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd off_FR+32(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd off_UR+32(%rsp), %xmm2
    subsd off_UL+32(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lcopy_FL:
    movsd off_FL(%rsp), %xmm0
    movsd %xmm0, (%r13)
    movsd off_FL+8(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd off_FL+16(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd off_FL+24(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd off_FL+32(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lcopy_FR:
    movsd off_FR(%rsp), %xmm0
    movsd %xmm0, (%r13)
    movsd off_FR+8(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd off_FR+16(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd off_FR+24(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd off_FR+32(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .Lnext

.Lzero:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r13)
    movsd %xmm0, 8(%r13)
    movsd %xmm0, 16(%r13)
    movsd %xmm0, 24(%r13)
    movsd %xmm0, 32(%r13)

.Lnext:
    add $56, %rbx
    add $56, %r12
    add $40, %r13
    add $8, %r14
    dec %r15
    jmp .Lloop

.Ldone:
    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
