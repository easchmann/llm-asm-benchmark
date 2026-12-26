    .text
    .globl mm3
    .type mm3, @function

# Z[M x N] = X[M x K] * Y[K x N], scalar, same summation order as the reference
.macro MATMUL M, N, K, X, Y, Z
    mov \M, %rdi
    mov \N, %rsi
    mov \K, %rdx
    mov \X, %r8
    mov \Y, %r9
    mov \Z, %r10
    lea 0(,%rsi,8), %rbx
    mov %r8, %r12
    xor %r11d, %r11d
.Li_\@:
    cmp %rdi, %r11
    jge .Ldone_\@
    xor %eax, %eax
.Lj_\@:
    cmp %rsi, %rax
    jge .Lni_\@
    lea (%r9,%rax,8), %r13
    xor %ecx, %ecx
    xorpd %xmm0, %xmm0
.Lk_\@:
    movsd (%r12,%rcx,8), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    add %rbx, %r13
    inc %rcx
    cmp %rdx, %rcx
    jl .Lk_\@
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .Lj_\@
.Lni_\@:
    lea (%r12,%rdx,8), %r12
    add %rbx, %r10
    inc %r11
    jmp .Li_\@
.Ldone_\@:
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
    # stack args: A 104, B 112, F 120, C 128, D 136, G 144

    # E = A*B
    MATMUL 0(%rsp), 8(%rsp), 16(%rsp), 104(%rsp), 112(%rsp), 40(%rsp)
    # F = C*D
    MATMUL 8(%rsp), 24(%rsp), 32(%rsp), 128(%rsp), 136(%rsp), 120(%rsp)
    # G = E*F
    MATMUL 0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 120(%rsp), 144(%rsp)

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
