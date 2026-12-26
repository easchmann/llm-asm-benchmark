    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp), %rbx        # B
    movq 64(%rsp), %rbp        # C
    movq 72(%rsp), %r12        # D

    # ---- phase 1: tmp = alpha*A*B ----
    movq %rsi, %rax
    shlq $3, %rax              # stride = nj*8
    movq %r9, %r14             # A row pointer
    xorq %r10, %r10            # i
.Li1:
    xorq %r11, %r11            # j
.Lj1:
    xorpd %xmm2, %xmm2
    xorq %r13, %r13            # k
    leaq (%rbx,%r11,8), %r15   # &B[0][j]
.Lk1:
    movsd (%r14,%r13,8), %xmm3
    mulsd %xmm0, %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    addq %rax, %r15
    incq %r13
    cmpq %rdx, %r13
    jl .Lk1
    movsd %xmm2, (%r8,%r11,8)
    incq %r11
    cmpq %rsi, %r11
    jl .Lj1
    addq %rax, %r8             # next tmp row
    leaq (%r14,%rdx,8), %r14   # next A row
    incq %r10
    cmpq %rdi, %r10
    jl .Li1

    # restore tmp start
    movq %rdi, %r14
    imulq %rsi, %r14
    shlq $3, %r14
    subq %r14, %r8
    movq %r8, %r14             # tmp row pointer

    # ---- phase 2: D = beta*D + tmp*C ----
    movq %rcx, %rax
    shlq $3, %rax              # stride = nl*8
    xorq %r10, %r10
.Li2:
    xorq %r11, %r11
.Lj2:
    movsd (%r12,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    xorq %r13, %r13
    leaq (%rbp,%r11,8), %r15
.Lk2:
    movsd (%r14,%r13,8), %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    addq %rax, %r15
    incq %r13
    cmpq %rsi, %r13
    jl .Lk2
    movsd %xmm2, (%r12,%r11,8)
    incq %r11
    cmpq %rcx, %r11
    jl .Lj2
    addq %rax, %r12
    leaq (%r14,%rsi,8), %r14
    incq %r10
    cmpq %rdi, %r10
    jl .Li2

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
