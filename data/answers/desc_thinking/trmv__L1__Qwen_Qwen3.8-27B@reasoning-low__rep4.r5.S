    .text
    .globl trmv
    .type trmv, @function

trmv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # r12 = n
    mov    %rsi, %r13      # r13 = L
    mov    %rdx, %r14      # r14 = x
    mov    %rcx, %r15      # r15 = y

    xor    %ebx, %ebx      # i = 0

.L_outer:
    cmp    %rbx, %r12
    jge    .L_done

    # Compute L row pointer: &L[i][0] = L + (i*n)*8
    mov    %r12, %rax
    imul   %rbx, %rax
    lea    (%r13, %rax, 8), %rax

    # Dot product length = i + 1
    lea    1(%rbx), %rcx

    # x always starts at the beginning
    mov    %r14, %rdx

    # Zero the SIMD accumulator
    vxorpd %ymm1, %ymm1, %ymm1

.L_dot_loop:
    cmp    $4, %rcx
    jl     .L_dot_tail
    vmovupd (%rax), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    add     $32, %rax
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .L_dot_loop

.L_dot_tail:
    # Horizontal reduction of ymm1 = [a, b, c, d] to scalar
    vextractf128 $1, %ymm1, %xmm2     # xmm2 = [c, d]
    vaddpd       %xmm2, %xmm1, %xmm1  # xmm1 = [a+c, b+d]
    vunpckhpd    %xmm1, %xmm1, %xmm2  # xmm2 = [b+d, b+d]
    vaddsd       %xmm2, %xmm1, %xmm1  # xmm1 = (a+c) + (b+d)
    vzeroupper

    # Handle remaining 0..3 elements with scalar mul+add
    test   %rcx, %rcx
    jz     .L_dot_store

    movsd  (%rax), %xmm3
    mulsd  (%rdx), %xmm3
    addsd  %xmm3, %xmm1
    add    $8, %rax
    add    $8, %rdx
    dec    %rcx
    jz     .L_dot_store

    movsd  (%rax), %xmm3
    mulsd  (%rdx), %xmm3
    addsd  %xmm3, %xmm1
    add    $8, %rax
    add    $8, %rdx
    dec    %rcx
    jz     .L_dot_store

    movsd  (%rax), %xmm3
    mulsd  (%rdx), %xmm3
    addsd  %xmm3, %xmm1

.L_dot_store:
    movsd  %xmm1, (%r15, %rbx, 8)

    inc    %rbx
    jmp    .L_outer

.L_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size trmv, .-trmv
