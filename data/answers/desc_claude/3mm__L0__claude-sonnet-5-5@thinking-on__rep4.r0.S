    .text
    .globl mm3
    .type mm3, @function

# Generic row-major product O[MxN] = X[MxK] * Y[KxN]
# r10=M r11=N r12=K r13=X r14=Y r15=O
# The k-summation order matches the reference, with separate mul and add (no FMA).
.macro MATMUL
    xor %ebx, %ebx
1:
    cmp %r10, %rbx
    jge 8f
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rsi
    mov %rbx, %rax
    imul %r11, %rax
    lea (%r15,%rax,8), %rdi
    xor %ebp, %ebp
2:
    lea 4(%rbp), %rax
    cmp %r11, %rax
    jg 5f
    vxorpd %ymm0, %ymm0, %ymm0
    lea (%r14,%rbp,8), %rdx
    xor %ecx, %ecx
3:
    vbroadcastsd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    lea (%rdx,%r11,8), %rdx
    inc %rcx
    cmp %r12, %rcx
    jl 3b
    vmovupd %ymm0, (%rdi,%rbp,8)
    add $4, %rbp
    jmp 2b
5:
    cmp %r11, %rbp
    jge 7f
    vxorpd %xmm0, %xmm0, %xmm0
    lea (%r14,%rbp,8), %rdx
    xor %ecx, %ecx
6:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    lea (%rdx,%r11,8), %rdx
    inc %rcx
    cmp %r12, %rcx
    jl 6b
    vmovsd %xmm0, (%rdi,%rbp,8)
    inc %rbp
    jmp 5b
7:
    inc %rbx
    jmp 1b
8:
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

    # Phase 1: E = A * B
    mov 0(%rsp), %r10
    mov 8(%rsp), %r11
    mov 16(%rsp), %r12
    mov 104(%rsp), %r13
    mov 112(%rsp), %r14
    mov 40(%rsp), %r15
    MATMUL

    # Phase 2: F = C * D
    mov 8(%rsp), %r10
    mov 24(%rsp), %r11
    mov 32(%rsp), %r12
    mov 128(%rsp), %r13
    mov 136(%rsp), %r14
    mov 120(%rsp), %r15
    MATMUL

    # Phase 3: G = E * F
    mov 0(%rsp), %r10
    mov 24(%rsp), %r11
    mov 8(%rsp), %r12
    mov 40(%rsp), %r13
    mov 120(%rsp), %r14
    mov 144(%rsp), %r15
    MATMUL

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
