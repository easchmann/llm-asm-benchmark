    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %r12        # y
    movq 72(%rsp), %r13        # z

    # Loop 1: update A
    xorq %r14, %r14
    movq %rsi, %rbx
.L1i:
    cmpq %rdi, %r14
    jge .L1done
    movsd (%rdx,%r14,8), %xmm2
    movsd (%r8,%r14,8), %xmm3
    xorq %r15, %r15
.L1j:
    cmpq %rdi, %r15
    jge .L1next
    movsd (%rcx,%r15,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rbx,%r15,8), %xmm5
    addsd %xmm4, %xmm5
    movsd (%r9,%r15,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx,%r15,8)
    incq %r15
    jmp .L1j
.L1next:
    leaq (%rbx,%rdi,8), %rbx
    incq %r14
    jmp .L1i
.L1done:

    # Loop 2: x[i] += beta * sum_j A[j][i]*y[j]; then += z[i]
    movq %rdi, %rax
    shlq $3, %rax              # row stride in bytes
    xorq %r14, %r14
.L2i:
    cmpq %rdi, %r14
    jge .L2done
    xorpd %xmm2, %xmm2
    leaq (%rsi,%r14,8), %rcx
    xorq %r15, %r15
.L2j:
    cmpq %rdi, %r15
    jge .L2end
    movsd (%rcx), %xmm3
    mulsd (%r12,%r15,8), %xmm3
    addsd %xmm3, %xmm2
    addq %rax, %rcx
    incq %r15
    jmp .L2j
.L2end:
    mulsd %xmm1, %xmm2
    addsd (%r11,%r14,8), %xmm2
    addsd (%r13,%r14,8), %xmm2
    movsd %xmm2, (%r11,%r14,8)
    incq %r14
    jmp .L2i
.L2done:

    # Loop 3: w[i] += alpha * sum_j A[i][j]*x[j]
    xorq %r14, %r14
    movq %rsi, %rcx
.L3i:
    cmpq %rdi, %r14
    jge .L3done
    xorpd %xmm2, %xmm2
    xorq %r15, %r15
.L3j:
    cmpq %rdi, %r15
    jge .L3end
    movsd (%rcx,%r15,8), %xmm3
    mulsd (%r11,%r15,8), %xmm3
    addsd %xmm3, %xmm2
    incq %r15
    jmp .L3j
.L3end:
    mulsd %xmm0, %xmm2
    addsd (%r10,%r14,8), %xmm2
    movsd %xmm2, (%r10,%r14,8)
    leaq (%rcx,%rdi,8), %rcx
    incq %r14
    jmp .L3i
.L3done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
