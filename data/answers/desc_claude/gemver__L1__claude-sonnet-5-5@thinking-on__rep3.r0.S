    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq 40(%rsp), %rbx        # w
    movq 48(%rsp), %r12        # x
    movq 56(%rsp), %r13        # y
    movq 64(%rsp), %rax        # z
    movq %rsi, %r14            # roving A pointer

    # Loop 1: A update
    xorq %r10, %r10
.L1i:
    cmpq %rdi, %r10
    jge .L1done
    movsd (%rdx,%r10,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    xorq %r11, %r11
.L1j:
    movsd (%rcx,%r11,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r11,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r14), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r14)
    addq $8, %r14
    incq %r11
    cmpq %rdi, %r11
    jl .L1j
    incq %r10
    jmp .L1i
.L1done:
    movq %rdi, %r8
    shlq $3, %r8               # row stride in bytes

    # Loop 2: x[i] += beta * sum_j A[j][i]*y[j]; then += z[i]
    xorq %r10, %r10
.L2i:
    cmpq %rdi, %r10
    jge .L2done
    leaq (%rsi,%r10,8), %rcx
    xorpd %xmm2, %xmm2
    xorq %r11, %r11
.L2j:
    movsd (%rcx), %xmm3
    mulsd (%r13,%r11,8), %xmm3
    addsd %xmm3, %xmm2
    addq %r8, %rcx
    incq %r11
    cmpq %rdi, %r11
    jl .L2j
    mulsd %xmm1, %xmm2
    movsd (%r12,%r10,8), %xmm3
    addsd %xmm2, %xmm3
    addsd (%rax,%r10,8), %xmm3
    movsd %xmm3, (%r12,%r10,8)
    incq %r10
    jmp .L2i
.L2done:

    # Loop 3: w[i] += alpha * sum_j A[i][j]*x[j]
    movq %rsi, %r14
    xorq %r10, %r10
.L3i:
    cmpq %rdi, %r10
    jge .L3done
    xorpd %xmm2, %xmm2
    xorq %r11, %r11
.L3j:
    movsd (%r14), %xmm3
    mulsd (%r12,%r11,8), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r14
    incq %r11
    cmpq %rdi, %r11
    jl .L3j
    mulsd %xmm0, %xmm2
    addsd (%rbx,%r10,8), %xmm2
    movsd %xmm2, (%rbx,%r10,8)
    incq %r10
    jmp .L3i
.L3done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
