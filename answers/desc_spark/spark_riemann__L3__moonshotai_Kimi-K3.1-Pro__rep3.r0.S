    .text
    .globl spark_riemann
    .type spark_riemann, @function

/*
 * Local stack layout:
 *
 *   0   left E                 8   right E
 *  16   left sound speed      24   right sound speed
 *  32   left conserved[5]     72   right conserved[5]
 * 112   left physical[5]     152   right physical[5]
 * 192   SL                   200   SR
 * 208   qs                   216   ps
 * 224   star state[5]
 * 264   hybrid               272   tiny
 * 280   selected E           288   selected S
 */
spark_riemann:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $304, %rsp

    movq    %r8, 264(%rsp)          /* hybrid */
    movsd   %xmm0, 272(%rsp)        /* tiny */

    leaq    1(%rdi), %rbx           /* number of faces: n + 1 */
    movq    %rdx, %r12              /* qp state of cell f-1 */
    leaq    56(%rsi), %r13          /* qm state of cell f */
    movq    %rcx, %r14              /* &shock[f] */
    movq    %r9, %r15               /* &flux[5*f] */

.Lface_loop:
    /* Densities and pressures are positive by contract. */
    movsd   272(%rsp), %xmm1
    movsd   0(%r12), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lzero_flux
    movsd   32(%r12), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lzero_flux
    movsd   0(%r13), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lzero_flux
    movsd   32(%r13), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lzero_flux

    /* Left sound speed: sqrt(gamma * p / rho). */
    movsd   40(%r12), %xmm0
    mulsd   32(%r12), %xmm0
    divsd   0(%r12), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 16(%rsp)

    /* Left total energy. */
    movsd   8(%r12), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%r12), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   48(%r12), %xmm0
    movsd   %xmm0, 0(%rsp)

    /* Left conserved vector. */
    movsd   0(%r12), %xmm0          /* rho */
    movsd   %xmm0, 32(%rsp)
    movsd   8(%r12), %xmm1
    mulsd   %xmm0, %xmm1            /* rho*u */
    movsd   %xmm1, 40(%rsp)
    movsd   16(%r12), %xmm2
    mulsd   %xmm0, %xmm2            /* rho*v */
    movsd   %xmm2, 48(%rsp)
    movsd   24(%r12), %xmm3
    mulsd   %xmm0, %xmm3            /* rho*w */
    movsd   %xmm3, 56(%rsp)
    movsd   0(%rsp), %xmm4
    movsd   %xmm4, 64(%rsp)

    /* Left physical flux. */
    movsd   %xmm1, 112(%rsp)        /* rho*u */
    movsd   %xmm1, %xmm0
    mulsd   8(%r12), %xmm0
    addsd   32(%r12), %xmm0
    movsd   %xmm0, 120(%rsp)        /* rho*u*u + p */
    movsd   %xmm1, %xmm0
    mulsd   16(%r12), %xmm0
    movsd   %xmm0, 128(%rsp)        /* rho*u*v */
    movsd   %xmm1, %xmm0
    mulsd   24(%r12), %xmm0
    movsd   %xmm0, 136(%rsp)        /* rho*u*w */
    movsd   0(%rsp), %xmm0
    addsd   32(%r12), %xmm0
    mulsd   8(%r12), %xmm0
    movsd   %xmm0, 144(%rsp)        /* (E+p)*u */

    /* Right sound speed. */
    movsd   40(%r13), %xmm0
    mulsd   32(%r13), %xmm0
    divsd   0(%r13), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 24(%rsp)

    /* Right total energy. */
    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%r13), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   48(%r13), %xmm0
    movsd   %xmm0, 8(%rsp)

    /* Right conserved vector. */
    movsd   0(%r13), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   8(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 80(%rsp)
    movsd   16(%r13), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 88(%rsp)
    movsd   24(%r13), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, 96(%rsp)
    movsd   8(%rsp), %xmm4
    movsd   %xmm4, 104(%rsp)

    /* Right physical flux. */
    movsd   %xmm1, 152(%rsp)
    movsd   %xmm1, %xmm0
    mulsd   8(%r13), %xmm0
    addsd   32(%r13), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   %xmm1, %xmm0
    mulsd   16(%r13), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   %xmm1, %xmm0
    mulsd   24(%r13), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   8(%rsp), %xmm0
    addsd   32(%r13), %xmm0
    mulsd   8(%r13), %xmm0
    movsd   %xmm0, 184(%rsp)

    /* Davis wave-speed estimates. */
    movsd   8(%r12), %xmm0
    subsd   16(%rsp), %xmm0
    movsd   8(%r13), %xmm1
    subsd   24(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)        /* SL */

    movsd   8(%r12), %xmm0
    addsd   16(%rsp), %xmm0
    movsd   8(%r13), %xmm1
    addsd   24(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)        /* SR */

    /* Select HLLE only in hybrid mode next to a flagged shock. */
    cmpq    $0, 264(%rsp)
    je      .Lhllc
    movq    0(%r14), %rax
    orq     8(%r14), %rax
    je      .Lhllc

    /* HLLE. */
    xorpd   %xmm0, %xmm0
    movsd   192(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    ja      .Lcopy_left_flux        /* SL > 0 */
    movsd   200(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lcopy_right_flux       /* SR < 0 */

    movsd   200(%rsp), %xmm3        /* SR */
    movsd   192(%rsp), %xmm4        /* SL */
    movsd   %xmm3, %xmm5
    mulsd   %xmm4, %xmm5            /* SR*SL */
    movsd   %xmm3, %xmm6
    subsd   %xmm4, %xmm6            /* SR-SL */
    xorl    %eax, %eax

.Lhlle_component_loop:
    movsd   112(%rsp,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0            /* SR*FL */
    movsd   152(%rsp,%rax,8), %xmm1
    mulsd   %xmm4, %xmm1            /* SL*FR */
    subsd   %xmm1, %xmm0
    movsd   72(%rsp,%rax,8), %xmm1
    subsd   32(%rsp,%rax,8), %xmm1  /* UR-UL */
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhlle_component_loop
    jmp     .Lnext_face

.Lhllc:
    xorpd   %xmm0, %xmm0
    movsd   192(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lcopy_left_flux        /* SL >= 0 */

    /*
     * qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL-pR)
     *      / (rhoR*(SR-uR) - rhoL*(SL-uL))
     */
    movsd   200(%rsp), %xmm0
    subsd   8(%r13), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm0, %xmm1            /* right numerator term */

    movsd   192(%rsp), %xmm2
    subsd   8(%r12), %xmm2
    movsd   40(%rsp), %xmm3
    mulsd   %xmm2, %xmm3            /* left numerator term */
    subsd   %xmm3, %xmm1
    addsd   32(%r12), %xmm1
    subsd   32(%r13), %xmm1

    movsd   200(%rsp), %xmm0
    subsd   8(%r13), %xmm0
    mulsd   0(%r13), %xmm0
    movsd   192(%rsp), %xmm2
    subsd   8(%r12), %xmm2
    mulsd   0(%r12), %xmm2
    subsd   %xmm2, %xmm0
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsp)        /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL. */
    movsd   192(%rsp), %xmm0
    subsd   8(%r12), %xmm0
    mulsd   0(%r12), %xmm0
    movsd   208(%rsp), %xmm1
    subsd   8(%r12), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   32(%r12), %xmm0
    movsd   %xmm0, 216(%rsp)

    xorpd   %xmm0, %xmm0
    movsd   208(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lhllc_star_left        /* qs >= 0 */

    movsd   200(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lhllc_star_right       /* qs < 0 and SR >= 0 */
    jmp     .Lcopy_right_flux       /* SR < 0 */

.Lhllc_star_left:
    movq    %r12, %r10              /* selected raw state */
    leaq    32(%rsp), %rdi          /* selected conserved vector */
    leaq    112(%rsp), %rsi         /* selected physical flux */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)        /* selected E */
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)        /* S = SL */
    jmp     .Lhllc_make_star

.Lhllc_star_right:
    movq    %r13, %r10
    leaq    72(%rsp), %rdi
    leaq    152(%rsp), %rsi
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)        /* S = SR */

.Lhllc_make_star:
    movsd   288(%rsp), %xmm3        /* S */
    movsd   %xmm3, %xmm0
    subsd   8(%r10), %xmm0          /* S-u */
    movsd   %xmm3, %xmm1
    subsd   208(%rsp), %xmm1        /* S-qs */
    divsd   %xmm1, %xmm0            /* r = (S-u)/(S-qs) */

    movsd   0(%r10), %xmm2
    mulsd   %xmm0, %xmm2            /* rho*r */
    movsd   %xmm2, 224(%rsp)

    movsd   %xmm2, %xmm4
    mulsd   208(%rsp), %xmm4
    movsd   %xmm4, 232(%rsp)        /* rho*r*qs */

    movsd   %xmm2, %xmm4
    mulsd   16(%r10), %xmm4
    movsd   %xmm4, 240(%rsp)        /* rho*v*r */

    movsd   %xmm2, %xmm4
    mulsd   24(%r10), %xmm4
    movsd   %xmm4, 248(%rsp)        /* rho*w*r */

    movsd   280(%rsp), %xmm4
    mulsd   %xmm0, %xmm4            /* E*r */
    movsd   216(%rsp), %xmm5
    mulsd   208(%rsp), %xmm5        /* ps*qs */
    movsd   32(%r10), %xmm6
    mulsd   8(%r10), %xmm6          /* p*u */
    subsd   %xmm6, %xmm5
    divsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 256(%rsp)        /* star energy */

    /* flux = physical_flux + S*(star_state - conserved). */
    xorl    %eax, %eax
.Lhllc_flux_loop:
    movsd   (%rsi,%rax,8), %xmm0
    movsd   224(%rsp,%rax,8), %xmm1
    subsd   (%rdi,%rax,8), %xmm1
    mulsd   288(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhllc_flux_loop
    jmp     .Lnext_face

.Lcopy_left_flux:
    leaq    112(%rsp), %rsi
    jmp     .Lcopy_flux

.Lcopy_right_flux:
    leaq    152(%rsp), %rsi

.Lcopy_flux:
    xorl    %eax, %eax
.Lcopy_flux_loop:
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lcopy_flux_loop
    jmp     .Lnext_face

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

.Lnext_face:
    addq    $56, %r12
    addq    $56, %r13
    addq    $8, %r14
    addq    $40, %r15
    decq    %rbx
    jne     .Lface_loop

    addq    $304, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
