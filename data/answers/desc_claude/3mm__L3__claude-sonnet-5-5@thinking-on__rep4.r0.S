    .text
    .globl mm3
    .type mm3, @function

# Z[M x N] = X[M x K] * Y[K x N]
# inputs in r10=M r11=N r12=K r13=X r14=Y r15=Z
.macro MATMUL
    xor %rax, %rax
1:
    cmp %r10, %rax
    jge 9f
    mov %rax, %rbx
    imul %r11, %rbx
    lea (%r15,%rbx,8), %rbx        # row of Z
    mov %rax, %rbp
    imul %r12, %rbp
    lea (%r13,%rbp,8), %rbp        # row of X
    pxor %xmm0, %xmm0
    xor %rcx, %rcx
2:
    movsd %xmm0, (%rbx,%rcx,8)
    inc %rcx
    cmp %r11, %rcx
    jl 2b
    xor %rdx, %rdx
3:
    cmp %r12, %rdx
    jge 8f
    movsd (%rbp,%rdx,8), %xmm1
    mov %rdx, %rsi
    imul %r11, %rsi
    lea (%r14,%rsi,8), %rsi        # row of Y
    xor %rcx, %rcx
4:
    movsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rbx,%rcx,8), %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    inc %rcx
    cmp %r11, %rcx
    jl 4b
    inc %rdx
    jmp 3b
8:
    inc %rax
    jmp 1b
9:
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    mov %rdi, 0(%rsp)      # ni
    mov %rsi, 8(%rsp)      # nj
    mov %rdx, 16(%rsp)     # nk
    mov %rcx, 24(%rsp)     # nl
    mov %r8, 32(%rsp)      # nm
    mov %r9, 40(%rsp)      # E

    # E = A*B
    mov 0(%rsp), %r10
    mov 8(%rsp), %r11
    mov 16(%rsp), %r12
    mov 104(%rsp), %r13    # A
    mov 112(%rsp), %r14    # B
    mov 40(%rsp), %r15     # E
    MATMUL

    # F = C*D
    mov 8(%rsp), %r10
    mov 24(%rsp), %r11
    mov 32(%rsp), %r12
    mov 128(%rsp), %r13    # C
    mov 136(%rsp), %r14    # D
    mov 120(%rsp), %r15    # F
    MATMUL

    # G = E*F
    mov 0(%rsp), %r10
    mov 24(%rsp), %r11
    mov 8(%rsp), %r12
    mov 40(%rsp), %r13     # E
    mov 120(%rsp), %r14    # F
    mov 144(%rsp), %r15    # G
    MATMUL

    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
