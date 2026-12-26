    .text
    .globl mm3
    .type mm3, @function

# out[M x N] = X[M x K] * Y[K x N], all row-major doubles
.macro MM M, N, K, O, X, Y
    mov \M, %rdi
    mov \N, %rsi
    mov \K, %rdx
    mov \O, %r8
    mov \X, %r9
    mov \Y, %r10
    xor %r11, %r11
1:  cmp %rdi, %r11
    jge 6f
    mov %r11, %rax
    imul %rdx, %rax
    lea (%r9,%rax,8), %r12
    mov %r11, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r15
    xor %rax, %rax
2:  cmp %rsi, %rax
    jge 5f
    xorpd %xmm0, %xmm0
    mov %r12, %rbx
    lea (%r10,%rax,8), %r13
    xor %rcx, %rcx
3:  cmp %rdx, %rcx
    jge 4f
    movsd (%rbx), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rbx
    lea (%r13,%rsi,8), %r13
    inc %rcx
    jmp 3b
4:  movsd %xmm0, (%r15,%rax,8)
    inc %rax
    jmp 2b
5:  inc %r11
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
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    # rsp+0=E, 8=nm, 16=nl, 24=nk, 32=nj, 40=ni
    # 104=A, 112=B, 120=F, 128=C, 136=D, 144=G
    MM 40(%rsp), 32(%rsp), 24(%rsp), 0(%rsp), 104(%rsp), 112(%rsp)
    MM 32(%rsp), 16(%rsp), 8(%rsp), 120(%rsp), 128(%rsp), 136(%rsp)
    MM 40(%rsp), 16(%rsp), 32(%rsp), 144(%rsp), 0(%rsp), 120(%rsp)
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
