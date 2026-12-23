    .text
    .globl mm3
    .type mm3, @function

# Computes Z[M x N] = X[M x K] * Y[K x N], row-major.
# Fixed registers: r12=M, r13=N, r14=K, r15=X, rbx=Y, rbp=Z.
# Clobbers rax, rcx, rdx, rsi, rdi, r8, r9, ymm0, ymm1.
.macro MM
    xor %eax, %eax
.Li\@:
    mov %rax, %rsi
    imul %r13, %rsi
    lea (%rbp,%rsi,8), %rsi
    xor %edx, %edx
.Lz\@:
    cmp %r13, %rdx
    jge .Lzd\@
    movq $0, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lz\@
.Lzd\@:
    mov %rax, %rdi
    imul %r14, %rdi
    lea (%r15,%rdi,8), %rdi
    xor %ecx, %ecx
    mov %rbx, %r8
.Lk\@:
    vbroadcastsd (%rdi,%rcx,8), %ymm0
    xor %edx, %edx
.Lj4\@:
    lea 4(%rdx), %r9
    cmp %r13, %r9
    jg .Ljs\@
    vmovupd (%r8,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rsi,%rdx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rdx,8)
    add $4, %rdx
    jmp .Lj4\@
.Ljs\@:
    cmp %r13, %rdx
    jge .Lkn\@
    vmovsd (%r8,%rdx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi,%rdx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rdx,8)
    inc %rdx
    jmp .Ljs\@
.Lkn\@:
    lea (%r8,%r13,8), %r8
    inc %rcx
    cmp %r14, %rcx
    jl .Lk\@
    inc %rax
    cmp %r12, %rax
    jl .Li\@
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    # locals: 0:ni 8:nj 16:nk 24:nl 32:nm 40:E
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)
    # stack args: A=104 B=112 F=120 C=128 D=136 G=144

    # E = A*B
    mov 0(%rsp), %r12
    mov 8(%rsp), %r13
    mov 16(%rsp), %r14
    mov 104(%rsp), %r15
    mov 112(%rsp), %rbx
    mov 40(%rsp), %rbp
    MM

    # F = C*D
    mov 8(%rsp), %r12
    mov 24(%rsp), %r13
    mov 32(%rsp), %r14
    mov 128(%rsp), %r15
    mov 136(%rsp), %rbx
    mov 120(%rsp), %rbp
    MM

    # G = E*F
    mov 0(%rsp), %r12
    mov 24(%rsp), %r13
    mov 8(%rsp), %r14
    mov 40(%rsp), %r15
    mov 120(%rsp), %rbx
    mov 144(%rsp), %rbp
    MM

    vzeroupper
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
