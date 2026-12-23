    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    mov    rbp, rsp
    sub    rsp, 48

    # Save arguments to stable locations
    movsd  -8(%rbp),  xmm0       # alpha
    movsd  -16(%rbp), xmm1       # beta
    mov    r13, rdi              # r13 = n
    mov    r10, rcx              # r10 = tmp
    # rsi = A, rdx = B, r8 = x, r9 = y

    # r14 = n & ~3 (length of vectorized portion)
    mov    r14, r13
    and    r14, -4

    xor    rbx, rbx              # i = 0

.Louter:
    # row_offset = i * n * 8 bytes
    mov    rax, r13
    imul   rax, rbx
    shl    rax, 3

    lea    r11, (rax)(%rsi)     # r11 = &A[i*n]
    lea    r12, (rax)(%rdx)     # r12 = &B[i*n]
    mov    r15, r8              # r15 = x (local pointer)

    # Zero vector accumulators
    vpxor  ymm0, ymm0, ymm0     # acc for A*x
    vpxor  ymm1, ymm1, ymm1     # acc for B*x

    # ---- Vectorized inner loop (4 doubles at a time) ----
    mov    rcx, r14
    test   rcx, rcx
    je     .Lscalar

.Lvec:
    vmovupd ymm2, (r11)
    vmovupd ymm3, (r12)
    vmovupd ymm4, (r15)
    vmulpd  ymm2, ymm2, ymm4
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm3, ymm3, ymm4
    vaddpd  ymm1, ymm1, ymm3
    add     r11, 32
    add     r12, 32
    add     r15, 32
    sub     rcx, 4
    jnz     .Lvec

    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 xmm2, ymm0, 1
    vaddpd     xmm2, xmm0, xmm2
    vhaddpd    xmm2, xmm2, xmm2
    movsd      -24(%rbp), xmm2

    # Horizontal sum of ymm1 -> scalar in xmm1
    vextractf128 xmm3, ymm1, 1
    vaddpd     xmm3, xmm1, xmm3
    vhaddpd    xmm3, xmm3, xmm3
    movsd      -32(%rbp), xmm3

    movsd    xmm0, -24(%rbp)
    movsd    xmm1, -32(%rbp)

    # Number of remaining scalar elements
    mov      rax, r13
    sub      rax, r14

.Lscalar:
    test   rax, rax
    je     .Lstore

    movsd  xmm2, (r11)
    movsd  xmm3, (r15)
    vmulpd xmm4, xmm2, xmm3
    vaddpd xmm0, xmm0, xmm4
    movsd  xmm2, (r12)
    vmulpd xmm4, xmm2, xmm3
    vaddpd xmm1, xmm1, xmm4
    add    r11, 8
    add    r12, 8
    add    r15, 8
    dec    rax
    jmp    .Lscalar

.Lstore:
    # xmm0 = dot(A[i,:], x)  = tmp[i]
    # xmm1 = dot(B[i,:], x)
    mov    rax, rbx
    shl    rax, 3               # byte offset = i * 8

    # Store tmp[i]
    movsd  (rax)(%r10), xmm0

    # y[i] = alpha * tmp[i] + beta * dot(B[i,:], x)
    movsd  xmm2, -8(%rbp)      # alpha
    vmulpd xmm2, xmm2, xmm0
    movsd  xmm3, -16(%rbp)    # beta
    vmulpd xmm3, xmm3, xmm1
    vaddpd xmm2, xmm2, xmm3
    movsd  (rax)(%r9), xmm2

    inc    rbx
    cmp    rbx, r13
    jl     .Louter

    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
