    .text
    .globl mm3
    .type mm3, @function

# Computes Z (M x N) = X (M x K) * Y (K x N); arguments are stack-slot offsets.
.macro MM M, N, K, X, Y, Z
    mov \M(%rsp), %r8
    mov \N(%rsp), %r9
    mov \K(%rsp), %r10
    mov \X(%rsp), %r11
    mov \Y(%rsp), %rbx
    mov \Z(%rsp), %rbp
    xor %r12, %r12
1:
    cmp %r8, %r12
    jge 6f
    mov %r12, %rax
    imul %r10, %rax
    lea (%r11,%rax,8), %r15
    xor %r13, %r13
2:
    cmp %r9, %r13
    jge 5f
    xorpd %xmm0, %xmm0
    lea (%rbx,%r13,8), %rdx
    xor %r14, %r14
3:
    cmp %r10, %r14
    jge 4f
    movsd (%r15,%r14,8), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    lea (%rdx,%r9,8), %rdx
    inc %r14
    jmp 3b
4:
    mov %r12, %rax
    imul %r9, %rax
    add %r13, %rax
    movsd %xmm0, (%rbp,%rax,8)
    inc %r13
    jmp 2b
5:
    inc %r12
    jmp 1b
6:
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # stack args: A at 56(%rsp) after 6 pushes, B 64, F 72, C 80, D 88, G 96
    sub $96, %rsp
    mov %rdi, 0(%rsp)      # ni
    mov %rsi, 8(%rsp)      # nj
    mov %rdx, 16(%rsp)     # nk
    mov %rcx, 24(%rsp)     # nl
    mov %r8, 32(%rsp)      # nm
    mov %r9, 40(%rsp)      # E
    mov 152(%rsp), %rax    # A
    mov %rax, 48(%rsp)
    mov 160(%rsp), %rax    # B
    mov %rax, 56(%rsp)
    mov 168(%rsp), %rax    # F
    mov %rax, 64(%rsp)
    mov 176(%rsp), %rax    # C
    mov %rax, 72(%rsp)
    mov 184(%rsp), %rax    # D
    mov %rax, 80(%rsp)
    mov 192(%rsp), %rax    # G
    mov %rax, 88(%rsp)

    MM 0, 8, 16, 48, 56, 40     # E = A*B
    MM 8, 24, 32, 72, 80, 64    # F = C*D
    MM 0, 24, 8, 40, 64, 88     # G = E*F

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
