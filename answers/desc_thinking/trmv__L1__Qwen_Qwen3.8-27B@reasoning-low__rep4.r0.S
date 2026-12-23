    .text
    .globl trmv
    .type trmv, @function

trmv:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi      # r12 = n
    mov    r13, rsi      # r13 = L
    mov    r14, rdx      # r14 = x
    mov    r15, rcx      # r15 = y

    xor    ebx, ebx      # i = 0

.L_outer:
    cmp    rbx, r12
    jge    .L_done

    # Compute L row pointer: &L[i][0] = L + (i*n)*8
    mov    rax, r12
    imul   rax, rbx
    lea    rax, [r13 + rax*8]

    # Dot product length = i + 1
    lea    rcx, [rbx + 1]

    # x always starts at the beginning
    mov    rdx, r14

    # Zero the SIMD accumulator
    vxorpd ymm1, ymm1, ymm1

.L_dot_loop:
    cmp    rcx, 4
    jl     .L_dot_tail
    vmovupd ymm0, [rax]
    vmulpd  ymm0, ymm0, [rdx]
    vaddpd  ymm1, ymm1, ymm0
    add     rax, 32
    add     rdx, 32
    sub     rcx, 4
    jmp     .L_dot_loop

.L_dot_tail:
    vzeroupper

    # Horizontal reduction of ymm1 to a scalar in xmm2
    # ymm1 = [a, b, c, d]
    movhlps xmm2, ymm1       # xmm2 = [c, d]
    addpd   xmm2, xmm1       # xmm2 = [a+c, b+d]
    movhlps xmm2, xmm2       # xmm2 = [b+d]
    addsd   xmm2, xmm2       # xmm2 = a+b+c+d

    # Handle remaining 0..3 elements with scalar mul+add
    test   rcx, rcx
    jz     .L_dot_store

    mulsd  xmm3, [rax]
    mulsd  xmm3, [rdx]
    addsd  xmm2, xmm3
    add    rax, 8
    add    rdx, 8
    dec    rcx
    jz     .L_dot_store

    mulsd  xmm3, [rax]
    mulsd  xmm3, [rdx]
    addsd  xmm2, xmm3
    add    rax, 8
    add    rdx, 8
    dec    rcx
    jz     .L_dot_store

    mulsd  xmm3, [rax]
    mulsd  xmm3, [rdx]
    addsd  xmm2, xmm3

.L_dot_store:
    mov    rsi, r15
    movsd  [rsi + rbx*8], xmm2

    inc    rbx
    jmp    .L_outer

.L_done:
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret

    .size trmv, .-trmv
