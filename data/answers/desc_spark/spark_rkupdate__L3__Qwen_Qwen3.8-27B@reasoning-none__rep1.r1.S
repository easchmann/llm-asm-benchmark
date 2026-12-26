    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $352, %rsp

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)
    movsd   %xmm2, -24(%rbp)
    movsd   %xmm3, -32(%rbp)
    movsd   %xmm4, -40(%rbp)
    movsd   %xmm5, -48(%rbp)
    movsd   %xmm6, -56(%rbp)

    # 0.5
    movl    $0x3FE00000, %eax
    shlq    $32, %rax
    movq    %rax, -64(%rbp)

    # factor = c3*dt/dx
    movsd   -40(%rbp), %xmm0
    mulsd   -8(%rbp), %xmm0
    divsd   -16(%rbp), %xmm0
    movsd   %xmm0, -72(%rbp)

    testq   %rbx, %rbx
    je      .Ldone

    xorq    %r15, %r15

.Lloop:
    movq    %r15, %rax
    imulq   $48, %rax
    movq    %r15, %rcx
    imulq   $40, %rcx

    leaq    (%r12, %rax), %r8
    leaq    (%r13, %rax), %r9
    leaq    (%r14, %rcx), %rdx
    leaq    40(%rdx), %rsi

    # s0
    movsd   0(%r8), %xmm0
    mulsd   8(%r8), %xmm0
    movsd   %xmm0, -80(%rbp)
    movsd   0(%r8), %xmm0
    mulsd   16(%r8), %xmm0
    movsd   %xmm0, -88(%rbp)
    movsd   0(%r8), %xmm0
    mulsd   24(%r8), %xmm0
    movsd   %xmm0, -96(%rbp)
    movsd   0(%r8), %xmm0
    mulsd   32(%r8), %xmm0
    movsd   %xmm0, -104(%rbp)
    movsd   0(%r8), %xmm0
    movsd   %xmm0, -112(%rbp)

    # s
    movsd   0(%r9), %xmm0
    mulsd   8(%r9), %xmm0
    movsd   %xmm0, -120(%rbp)
    movsd   0(%r9), %xmm0
    mulsd   16(%r9), %xmm0
    movsd   %xmm0, -128(%rbp)
    movsd   0(%r9), %xmm0
    mulsd   24(%r9), %xmm0
    movsd   %xmm0, -136(%rbp)
    movsd   0(%r9), %xmm0
    mulsd   32(%r9), %xmm0
    movsd   %xmm0, -144(%rbp)
    movsd   0(%r9), %xmm0
    movsd   %xmm0, -152(%rbp)

    # factor
    movsd   -72(%rbp), %xmm0

    # Flux
    movsd   0(%rsi), %xmm1
    movsd   0(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -160(%rbp)
    movsd   8(%rsi), %xmm1
    movsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -168(%rbp)
    movsd   16(%rsi), %xmm1
    movsd   16(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -176(%rbp)
    movsd   24(%rsi), %xmm1
    movsd   24(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -184(%rbp)
    movsd   32(%rsi), %xmm1
    movsd   32(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)

    # new_mass
    movsd   -24(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -152(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -160(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -48(%rbp), %xmm5
    ucomisd %xmm5, %xmm2
    jb      .Lmass_small
    jmp     .Lmass_ok
.Lmass_small:
    movsd   %xmm5, %xmm2
.Lmass_ok:
    movsd   %xmm2, -200(%rbp)   # save new_mass
    movsd   %xmm2, 0(%r9)

    # new_vx
    movsd   -24(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -120(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -168(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%r9)

    # new_vy
    movsd   -24(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -128(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -176(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r9)

    # new_vz
    movsd   -24(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -136(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -184(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%r9)

    # new_energy
    movsd   -24(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -144(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -192(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm3
    ucomisd %xmm3, %xmm2
    jb      .Le_small
    jmp     .Le_ok
.Le_small:
    movsd   %xmm3, %xmm2
.Le_ok:
    movsd   %xmm2, -208(%rbp)   # save new_e_per_mass
    movsd   %xmm2, 32(%r9)

    # Compute ie = e_per_mass - 0.5*(vx^2+vy^2+vz^2)
    movsd   8(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   24(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm2
    movsd   -64(%rbp), %xmm3     # 0.5
    mulsd   %xmm3, %xmm2
    movsd   -208(%rbp), %xmm0
    subsd   %xmm2, %xmm0         # new_ie
    movsd   -56(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lie_small
    jmp     .Lie_ok
.Lie_small:
    movsd   %xmm1, %xmm0
.Lie_ok:
    movsd   %xmm0, 40(%r9)

    # Increment i
    addq    $1, %r15
    cmpq    %rbx, %r15
    jne     .Lloop

.Ldone:
    add     $352, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
