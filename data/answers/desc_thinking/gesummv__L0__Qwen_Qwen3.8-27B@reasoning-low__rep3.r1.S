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
    sub    rsp, 24

    # Save arguments
    movsd  xmm0, -8(%rbp)       # save alpha
    movsd  xmm1, -16(%rbp)      # save beta
    mov    r13, rdi             # r13 = n
    mov    r12, rsi             # r12 = A
    mov    r14, rdx             # r14 = B
    mov    rbx, rcx             # rbx = tmp
    mov    r15, r8              # r15 = x
    mov    r11, r9              # r11 = y

    xor    r10, r10             # i = 0

.Louter:
    # row_offset = i * n * 8
    mov    rax, r13
    imul   rax, r10
    shl    rax, 3

    lea    rcx, (rax)(%r12)     # rcx = &A[i*n]
    lea    rdx, (rax)(%r14)     # rdx = &B[i*n]
    mov    rdi, r15             # rdi = x

    vpxor  xmm0, xmm0, xmm0     # acc_A = 0
    vpxor  xmm1, xmm1, xmm1     # acc_B = 0

    mov    r8, r13
    shr    r8, 1                # r8 = n >> 1 (number of 2-wide iterations)

.Lvec:
    test   r8, r8
    je     .Lvec_done
    vmovupd (rcx), xmm2
    vmovupd (rdx), xmm3
    vmovupd (rdi), xmm4
    vmulpd  xmm2, xmm4, xmm2
    vaddpd  xmm2, xmm0, xmm0
    vmulpd  xmm3, xmm4, xmm3
    vaddpd  xmm3, xmm1, xmm1
    add     rcx, 16
    add     rdx, 16
    add     rdi, 16
    dec     r8
    jmp     .Lvec

.Lvec_done:
    # Horizontal sum: reduce 2 doubles to 1
    vhaddpd  xmm0, xmm0, xmm0
    vhaddpd  xmm1, xmm1, xmm1

    # Scalar tail for odd n
    mov    r8, r13
    and    r8, 1

.Lscalar:
    test   r8, r8
    je     .Lcompute
    vmulsd (rcx), (rdi), xmm2
    vaddsd xmm0, xmm2, xmm0
    vmulsd (rdx), (rdi), xmm2
    vaddsd xmm1, xmm2, xmm1
    add    rcx, 8
    add    rdx, 8
    add    rdi, 8
    dec    r8
    jmp    .Lscalar

.Lcompute:
    # xmm0 (low) = dot(A[i,:], x) = tmp[i]
    # xmm1 (low) = dot(B[i,:], x)
    mov    rax, r10
    shl    rax, 3

    # Store tmp[i]
    movsd  xmm0, (rax)(%rbx)

    # y[i] = alpha * tmp[i] + beta * dot(B[i,:], x)
    vmulsd -8(%rbp), xmm0, xmm2
    vmulsd -16(%rbp), xmm1, xmm3
    vaddsd xmm2, xmm3, xmm2
    movsd  xmm2, (rax)(%r11)

    inc    r10
    cmp    r10, r13
    jl     .Louter

    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
