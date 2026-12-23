    .file   "spark_rkupdate.S"
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    movsd   8(%rbp), %xmm8
    movsd   16(%rbp), %xmm9

    divsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm10
    xorpd   %xmm11, %xmm11
    subsd   %xmm10, %xmm11
    mulsd   %xmm4, %xmm11

    movsd   %xmm2, 8(%rbp)
    movsd   %xmm3, 16(%rbp)
    movsd   %xmm4, 24(%rbp)

    movsd   .LC0, %xmm12

    xorq    %rax, %rax

.L_loop:
    cmpq    %r12, %rax
    jge     .L_done

    imulq   $6, %rax, %rcx
    lea     (%r13, %rcx, 1), %rbx
    lea     (%r14, %rcx, 1), %r8

    imulq   $5, %rax, %rcx
    lea     (%r15, %rcx, 1), %r9
    lea     5(%r9), %r10

    subl    $40, %rsp

    # u[0] = c1*a0 + c2*b0 + c3nr*(fr0-fl0)
    movsd   0(%rbx), %xmm0
    movsd   8(%rbp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   0(%r8), %xmm1
    movsd   16(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r9), %xmm1
    movsd   0(%r10), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rsp)

    # rho = max(u0, smalldens)
    movsd   (%rsp), %xmm0
    comisd  %xmm0, %xmm8
    ja      .L_r0
    movsd   %xmm8, (%rsp)
.L_r0:
    movsd   (%rsp), %xmm0   # rho

    # u[1]
    movsd   0(%rbx), %xmm1
    mulsd   8(%rbx), %xmm1
    movsd   8(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%r8), %xmm3
    mulsd   8(%r8), %xmm3
    movsd   16(%rbp), %xmm2
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    movsd   8(%r9), %xmm3
    movsd   8(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 8(%rsp)

    # u[2]
    movsd   0(%rbx), %xmm1
    mulsd   16(%rbx), %xmm1
    movsd   8(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%r8), %xmm3
    mulsd   16(%r8), %xmm3
    movsd   16(%rbp), %xmm2
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    movsd   16(%r9), %xmm3
    movsd   16(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 16(%rsp)

    # u[3]
    movsd   0(%rbx), %xmm1
    mulsd   24(%rbx), %xmm1
    movsd   8(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%r8), %xmm3
    mulsd   24(%r8), %xmm3
    movsd   16(%rbp), %xmm2
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    movsd   24(%r9), %xmm3
    movsd   24(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 24(%rsp)

    # u[4]
    movsd   0(%rbx), %xmm1
    mulsd   32(%rbx), %xmm1
    movsd   8(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    movsd   16(%rbp), %xmm2
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    movsd   32(%r9), %xmm3
    movsd   32(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 32(%rsp)

    # rho in xmm0
    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1       # vx
    movsd   16(%rsp), %xmm2
    divsd   %xmm0, %xmm2       # vy
    movsd   24(%rsp), %xmm3
    divsd   %xmm0, %xmm3       # vz
    movsd   32(%rsp), %xmm4
    divsd   %xmm0, %xmm4       # e

    comisd  %xmm4, %xmm9
    ja      .L_eok
    movsd   %xmm9, %xmm4
.L_eok:

    mulsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm4

    comisd  %xmm4, %xmm9
    ja      .L_eiok
    movsd   %xmm9, %xmm4
.L_eiok:

    movsd   %xmm0, 0(%r8)
    movsd   %xmm1, 8(%r8)
    movsd   %xmm2, 16(%r8)
    movsd   %xmm3, 24(%r8)
    movsd   %xmm4, 32(%r8)
    movsd   8(%rsp), 40(%r8)  # No, EINT is index 5, at offset 40

    addq    $40, %rsp
    addq    $1, %rax
    jmp     .L_loop

.L_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.LC0:
    .value  0, 0x0000000000000000, 0x3fe0000000000000
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
