    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .equ LOC_TINY,   0
    .equ LOC_SL,     8
    .equ LOC_SR,    16
    .equ LOC_QS,    24
    .equ LOC_PS,    32
    .equ LOC_S,     40
    .equ LOC_D,     48
    .equ LOC_SRSL,  56
    .equ LOC_DEN,   64
    .equ U_L,       80
    .equ U_R,      120
    .equ F_L,      160
    .equ F_R,      200
    .equ U_STAR,   240

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $384, %rsp

    movsd   %xmm0, LOC_TINY(%rsp)

    /*
     * r12 = qp state left of the current face
     * r13 = qm state right of the current face
     * r14 = &shock[f]
     * rbx = &flux[5*f]
     * r15 = number of faces remaining
     * r8  = hybrid
     */
    movq    %rdx, %r12
    leaq    56(%rsi), %r13
    movq    %rcx, %r14
    movq    %r9, %rbx
    leaq    1(%rdi), %r15

.Lface_loop:
    /* Test rho_L, rho_R, p_L, p_R for 0 < value < tiny. */
    xorpd   %xmm1, %xmm1

    movsd   0(%r12), %xmm2
    ucomisd %xmm1, %xmm2
    jbe     .Lcheck_rho_r
    ucomisd LOC_TINY(%rsp), %xmm2
    jb      .Lzero_face

.Lcheck_rho_r:
    movsd   0(%r13), %xmm2
    ucomisd %xmm1, %xmm2
    jbe     .Lcheck_p_l
    ucomisd LOC_TINY(%rsp), %xmm2
    jb      .Lzero_face

.Lcheck_p_l:
    movsd   32(%r12), %xmm2
    ucomisd %xmm1, %xmm2
    jbe     .Lcheck_p_r
    ucomisd LOC_TINY(%rsp), %xmm2
    jb      .Lzero_face

.Lcheck_p_r:
    movsd   32(%r13), %xmm2
    ucomisd %xmm1, %xmm2
    jbe     .Lstates_ok
    ucomisd LOC_TINY(%rsp), %xmm2
    jb      .Lzero_face

.Lstates_ok:
    /* c_L = sqrt(gamma_L * p_L / rho_L). */
    movsd   40(%r12), %xmm0
    mulsd   32(%r12), %xmm0
    divsd   0(%r12), %xmm0
    sqrtsd  %xmm0, %xmm0

    movsd   8(%r12), %xmm1
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2          /* u_L - c_L */
    addsd   %xmm0, %xmm1          /* u_L + c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R). */
    movsd   40(%r13), %xmm0
    mulsd   32(%r13), %xmm0
    divsd   0(%r13), %xmm0
    sqrtsd  %xmm0, %xmm0

    movsd   8(%r13), %xmm3
    movapd  %xmm3, %xmm4
    subsd   %xmm0, %xmm4          /* u_R - c_R */
    minsd   %xmm4, %xmm2          /* SL */
    addsd   %xmm0, %xmm3          /* u_R + c_R */
    maxsd   %xmm3, %xmm1          /* SR */

    movsd   %xmm2, LOC_SL(%rsp)
    movsd   %xmm1, LOC_SR(%rsp)

    /* Construct U_L and F_L. */
    movsd   0(%r12), %xmm5        /* rho */
    movsd   8(%r12), %xmm6        /* u */
    movapd  %xmm5, %xmm7
    mulsd   %xmm6, %xmm7          /* rho*u */

    movapd  %xmm6, %xmm0
    mulsd   %xmm6, %xmm0          /* u^2 */
    movsd   16(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0          /* u^2+v^2+w^2 */
    mulsd   %xmm5, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   48(%r12), %xmm0       /* E_L */

    movsd   %xmm5, U_L+0(%rsp)
    movsd   %xmm7, U_L+8(%rsp)
    movsd   16(%r12), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, U_L+16(%rsp)
    movsd   24(%r12), %xmm2
    mulsd   %xmm5, %xmm2
    movsd   %xmm2, U_L+24(%rsp)
    movsd   %xmm0, U_L+32(%rsp)

    movsd   %xmm7, F_L+0(%rsp)
    movapd  %xmm7, %xmm3
    mulsd   %xmm6, %xmm3
    addsd   32(%r12), %xmm3
    movsd   %xmm3, F_L+8(%rsp)
    movapd  %xmm7, %xmm4
    mulsd   16(%r12), %xmm4
    movsd   %xmm4, F_L+16(%rsp)
    movapd  %xmm7, %xmm4
    mulsd   24(%r12), %xmm4
    movsd   %xmm4, F_L+24(%rsp)
    movapd  %xmm0, %xmm1
    addsd   32(%r12), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, F_L+32(%rsp)

    /* Construct U_R and F_R. */
    movsd   0(%r13), %xmm5
    movsd   8(%r13), %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm6, %xmm7

    movapd  %xmm6, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   48(%r13), %xmm0       /* E_R */

    movsd   %xmm5, U_R+0(%rsp)
    movsd   %xmm7, U_R+8(%rsp)
    movsd   16(%r13), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, U_R+16(%rsp)
    movsd   24(%r13), %xmm2
    mulsd   %xmm5, %xmm2
    movsd   %xmm2, U_R+24(%rsp)
    movsd   %xmm0, U_R+32(%rsp)

    movsd   %xmm7, F_R+0(%rsp)
    movapd  %xmm7, %xmm3
    mulsd   %xmm6, %xmm3
    addsd   32(%r13), %xmm3
    movsd   %xmm3, F_R+8(%rsp)
    movapd  %xmm7, %xmm4
    mulsd   16(%r13), %xmm4
    movsd   %xmm4, F_R+16(%rsp)
    movapd  %xmm7, %xmm4
    mulsd   24(%r13), %xmm4
    movsd   %xmm4, F_R+24(%rsp)
    movapd  %xmm0, %xmm1
    addsd   32(%r13), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, F_R+32(%rsp)

    /* Select HLLE only for a hybrid face adjacent to a marked shock. */
    testq   %r8, %r8
    je      .Lhllc
    cmpq    $0, 0(%r14)
    jne     .Lhlle
    cmpq    $0, 8(%r14)
    jne     .Lhlle
    jmp     .Lhllc

.Lhlle:
    movsd   LOC_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_fl             /* SL > 0 */

    movsd   LOC_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_fr             /* SR < 0 */

    movsd   LOC_SR(%rsp), %xmm0
    mulsd   LOC_SL(%rsp), %xmm0
    movsd   %xmm0, LOC_SRSL(%rsp)

    movsd   LOC_SR(%rsp), %xmm0
    subsd   LOC_SL(%rsp), %xmm0
    movsd   %xmm0, LOC_DEN(%rsp)

    xorl    %eax, %eax
.Lhlle_component_loop:
    movsd   LOC_SR(%rsp), %xmm0
    mulsd   F_L(%rsp,%rax), %xmm0

    movsd   LOC_SL(%rsp), %xmm1
    mulsd   F_R(%rsp,%rax), %xmm1
    subsd   %xmm1, %xmm0

    movsd   U_R(%rsp,%rax), %xmm1
    subsd   U_L(%rsp,%rax), %xmm1
    mulsd   LOC_SRSL(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    divsd   LOC_DEN(%rsp), %xmm0
    movsd   %xmm0, 0(%rbx,%rax)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhlle_component_loop
    jmp     .Ladvance

.Lhllc:
    movsd   LOC_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lcopy_fl             /* SL >= 0 */

    /*
     * qs numerator and denominator.  xmm4 retains
     * rho_L*(SL-u_L), which is also needed for ps.
     */
    movsd   LOC_SR(%rsp), %xmm0
    subsd   8(%r13), %xmm0        /* SR-u_R */

    movsd   0(%r13), %xmm1
    mulsd   %xmm0, %xmm1          /* rho_R*(SR-u_R) */

    movsd   F_R+0(%rsp), %xmm2
    mulsd   %xmm0, %xmm2          /* rho_R*u_R*(SR-u_R) */

    movsd   LOC_SL(%rsp), %xmm3
    subsd   8(%r12), %xmm3        /* SL-u_L */

    movsd   0(%r12), %xmm4
    mulsd   %xmm3, %xmm4          /* rho_L*(SL-u_L) */

    movsd   F_L+0(%rsp), %xmm5
    mulsd   %xmm3, %xmm5          /* rho_L*u_L*(SL-u_L) */

    subsd   %xmm5, %xmm2
    addsd   32(%r12), %xmm2
    subsd   32(%r13), %xmm2

    subsd   %xmm4, %xmm1
    divsd   %xmm1, %xmm2
    movsd   %xmm2, LOC_QS(%rsp)

    movapd  %xmm2, %xmm0
    subsd   8(%r12), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   32(%r12), %xmm0
    movsd   %xmm0, LOC_PS(%rsp)

    xorpd   %xmm1, %xmm1
    movapd  %xmm2, %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_use_left       /* qs >= 0 */

    movsd   LOC_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_use_right      /* SR >= 0 */
    jmp     .Lcopy_fr

.Lhllc_use_left:
    movq    %r12, %r10            /* selected state */
    leaq    U_L(%rsp), %r11       /* selected U */
    leaq    F_L(%rsp), %rcx       /* selected F */
    movsd   LOC_SL(%rsp), %xmm0
    movsd   %xmm0, LOC_S(%rsp)
    jmp     .Lhllc_star

.Lhllc_use_right:
    movq    %r13, %r10
    leaq    U_R(%rsp), %r11
    leaq    F_R(%rsp), %rcx
    movsd   LOC_SR(%rsp), %xmm0
    movsd   %xmm0, LOC_S(%rsp)

.Lhllc_star:
    movsd   LOC_S(%rsp), %xmm0
    subsd   LOC_QS(%rsp), %xmm0
    movsd   %xmm0, LOC_D(%rsp)    /* d = S-qs */

    movsd   LOC_S(%rsp), %xmm0
    subsd   8(%r10), %xmm0
    divsd   LOC_D(%rsp), %xmm0    /* a = (S-u_K)/d */

    movsd   0(%r10), %xmm1
    mulsd   %xmm0, %xmm1          /* rho*a */
    movsd   %xmm1, U_STAR+0(%rsp)

    movapd  %xmm1, %xmm2
    mulsd   LOC_QS(%rsp), %xmm2
    movsd   %xmm2, U_STAR+8(%rsp)

    movapd  %xmm1, %xmm2
    mulsd   16(%r10), %xmm2
    movsd   %xmm2, U_STAR+16(%rsp)

    movapd  %xmm1, %xmm2
    mulsd   24(%r10), %xmm2
    movsd   %xmm2, U_STAR+24(%rsp)

    movsd   32(%r11), %xmm2       /* E_K */
    mulsd   %xmm0, %xmm2          /* E_K*a */

    movsd   LOC_PS(%rsp), %xmm3
    mulsd   LOC_QS(%rsp), %xmm3
    movsd   32(%r10), %xmm4
    mulsd   8(%r10), %xmm4
    subsd   %xmm4, %xmm3
    divsd   LOC_D(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, U_STAR+32(%rsp)

    /* F = F_K + S*(U_star-U_K). */
    xorl    %eax, %eax
.Lhllc_component_loop:
    movsd   0(%rcx,%rax), %xmm0
    movsd   U_STAR(%rsp,%rax), %xmm1
    subsd   0(%r11,%rax), %xmm1
    mulsd   LOC_S(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rbx,%rax)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhllc_component_loop
    jmp     .Ladvance

.Lcopy_fl:
    movupd  F_L+0(%rsp), %xmm0
    movupd  %xmm0, 0(%rbx)
    movupd  F_L+16(%rsp), %xmm0
    movupd  %xmm0, 16(%rbx)
    movsd   F_L+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx)
    jmp     .Ladvance

.Lcopy_fr:
    movupd  F_R+0(%rsp), %xmm0
    movupd  %xmm0, 0(%rbx)
    movupd  F_R+16(%rsp), %xmm0
    movupd  %xmm0, 16(%rbx)
    movsd   F_R+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx)
    jmp     .Ladvance

.Lzero_face:
    pxor    %xmm0, %xmm0
    movupd  %xmm0, 0(%rbx)
    movupd  %xmm0, 16(%rbx)
    movsd   %xmm0, 32(%rbx)

.Ladvance:
    addq    $56, %r12
    addq    $56, %r13
    addq    $8, %r14
    addq    $40, %rbx
    decq    %r15
    jne     .Lface_loop

    addq    $384, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
