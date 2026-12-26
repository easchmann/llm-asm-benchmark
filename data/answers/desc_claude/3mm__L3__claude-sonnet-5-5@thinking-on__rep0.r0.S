    .text
    .globl mm3
    .type mm3, @function

# helper: dst(M x N) = X(M x K) * Y(K x N)
# rdi=M, rsi=N, rdx=K, rcx=dst, r8=X, r9=Y
# clobbers rax, rdi, rcx, r8, r10, r11, xmm0-xmm2
mm3_helper:
.Li:
    xorl %eax, %eax
    xorpd %xmm1, %xmm1
.Lz:
    movsd %xmm1, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jne .Lz
    movq %r9, %r10
    movq %rdx, %r11
.Lk:
    movsd (%r8), %xmm0
    addq $8, %r8
    xorl %eax, %eax
.Lj:
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%rcx,%rax,8), %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jne .Lj
    leaq (%r10,%rsi,8), %r10
    decq %r11
    jnz .Lk
    leaq (%rcx,%rsi,8), %rcx
    decq %rdi
    jnz .Li
    ret

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    movq %r8, %rbx         # nm
    movq %r9, %rbp         # E

    # E = A*B
    movq %r12, %rdi
    movq %r13, %rsi
    movq %r14, %rdx
    movq %rbp, %rcx
    movq 56(%rsp), %r8
    movq 64(%rsp), %r9
    call mm3_helper

    # F = C*D
    movq %r13, %rdi
    movq %r15, %rsi
    movq %rbx, %rdx
    movq 72(%rsp), %rcx
    movq 80(%rsp), %r8
    movq 88(%rsp), %r9
    call mm3_helper

    # G = E*F
    movq %r12, %rdi
    movq %r15, %rsi
    movq %r13, %rdx
    movq 96(%rsp), %rcx
    movq %rbp, %r8
    movq 72(%rsp), %r9
    call mm3_helper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
