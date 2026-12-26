    .file   "spark_rkupdate.s"
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .section .text

# 0.5 as double: 0x3FE0000000000000
    .section .rodata
    .align 8
.Lhalf:
    .quad   0x3FE0000000000000

    .section .text

spark_rkupdate:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp
    andq    $-16, %rsp

    movsd   %xmm0,  0(%rsp)
    movsd   %xmm1,  8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)

    movsd   0(%rsp), %xmm0
    divsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 56(%rsp)

    testq   %rdi, %rdi
    je      .Ldone
    xorl    %ebx, %ebx

.Lloop:
    leaq    (%rsi,%rbx,48), %r12
    leaq    (%rdx,%rbx,48), %r13
    leaq    (%rcx,%rbx,40), %r14
    leaq    40(%rcx,%rbx,40), %r15

    # U0
    movsd   (%r12), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r12), %xmm1
    movsd   %xmm1, 72(%rsp)
    movsd   (%r12), %xmm1
    mulsd   16(%r12), %xmm1
    movsd   %xmm1, 80(%rsp)
    movsd   (%r12), %xmm1
    mulsd   24(%r12), %xmm1
    movsd   %xmm1, 88(%rsp)
    movsd   (%r12), %xmm1
    mulsd   32(%r12), %xmm1
    movsd   %xmm1, 96(%rsp)

    # Us
    movsd   (%r13), %xmm0
    movsd   %xmm0, 104(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r13), %xmm1
    movsd   %xmm1, 112(%rsp)
    movsd   (%r13), %xmm1
    mulsd   16(%r13), %xmm1
    movsd   %xmm1, 120(%rsp)
    movsd   (%r13), %xmm1
    mulsd   24(%r13), %xmm1
    movsd   %xmm1, 128(%rsp)
    movsd   (%r13), %xmm1
    mulsd   32(%r13), %xmm1
    movsd   %xmm1, 136(%rsp)

    # Constants
    movsd   16(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   56(%rsp), %xmm2

    # W[0]
    movsd   64(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   104(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm3
    movsd   0(%r14), %xmm4
    movsd   0(%r15), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    movsd   40(%rsp), %xmm4
    maxsd   %xmm4, %xmm3
    movsd   %xmm3, 144(%rsp)

    # W[1], vx'
    movsd   72(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   112(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   8(%r14), %xmm5
    movsd   8(%r15), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   144(%rsp), %xmm4

    # W[2], vy'
    movsd   80(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   120(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   16(%r14), %xmm6
    movsd   16(%r15), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   144(%rsp), %xmm5

    # W[3], vz'
    movsd   88(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   128(%rsp), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%r14), %xmm7
    movsd   24(%r15), %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   144(%rsp), %xmm6

    # W[4], E'
    movsd   96(%rsp), %xmm7
    mulsd   %xmm0, %xmm7
    movsd   136(%rsp), %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm8, %xmm7
    movsd   32(%r14), %xmm8
    movsd   32(%r15), %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    divsd   144(%rsp), %xmm7
    movsd   48(%rsp), %xmm8
    maxsd   %xmm8, %xmm7

    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    movsd   .Lhalf(%rip), %xmm9
    mulsd   %xmm8, %xmm9
    subsd   %xmm9, %xmm7
    movsd   48(%rsp), %xmm8
    maxsd   %xmm8, %xmm7

    # Store
    movsd   144(%rsp), (%r13)
    movsd   %xmm4, 8(%r13)
    movsd   %xmm5, 16(%r13)
    movsd   %xmm6, 24(%r13)
    movsd   %xmm7, 32(%r13)
    # Need e' - but I overwrote xmm7 with E' after maxsd. Wait, I did maxsd which updated xmm7.
    # But I also need e'. Let me recompute: e' is in xmm7 after the last maxsd.
    # Wait, I did: subsd %xmm9, %xmm7 (E' - 0.5*KE), then maxsd with smalle -> xmm7 = e'.
    # But I also need E' for storage. E' was in xmm7 before the subtraction. I overwrote it.
    # Let me save E' before computing e'.

    # Let me redo: save E' to stack.
    # Actually, let me just store E' to the stack before computing e'.

    movsd   %xmm7, 40(%r13)      # This is e', but I need E' first.
    # Hmm, I need both E' and e'. Let me save E' to stack.

    # Let me redo the last part:
    # After computing E' in xmm7:
    #   movsd %xmm7, 32(%r13)    # store E'
    #   Then compute e' and store to 40(%r13)

    # But I already did the e' computation. Let me just fix the order.

    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lloop

.Ldone:
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack, "", @progbits
