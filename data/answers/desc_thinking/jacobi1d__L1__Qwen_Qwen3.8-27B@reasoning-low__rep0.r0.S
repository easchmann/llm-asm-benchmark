    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.Lthree:
        .double 3.0

    .text

jacobi1d:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r15

    mov    r12, rdx            # r12 = A
    mov    r13, rcx            # r13 = B

    # r15 = count = n - 2
    lea    r15, [rsi - 2]
    # rbx = full_groups = count >> 2
    mov    rbx, r15
    shr    rbx, 2
    # r15 = remainder = count & 3
    and    r15, 3

    # rdi = tsteps (outer loop counter)

.outer:
    # ===== Pass 1: A -> B =====
    lea    rsi, [r12]          # src = A[0]
    lea    rdx, [r13 + 8]     # dst = B[1]
    mov    rax, rbx
    jz     .a2b_tail
.a2b_vec:
    movupd xmm0, [rsi]            # A[k], A[k+1], A[k+2], A[k+3]
    movupd xmm1, [rsi + 32]       # A[k+4], A[k+5], A[k+6], A[k+7]
    # shift1 = [A[k+1], A[k+2], A[k+3], A[k+4]]
    pshufd xmm2, xmm0, 0xF9      # [A[k+1], A[k+2], A[k+3], A[k+3]]
    pshufd xmm5, xmm1, 0x00      # [A[k+4], A[k+4], A[k+4], A[k+4]]
    pblendd xmm2, xmm5, 0xC0     # [A[k+1], A[k+2], A[k+3], A[k+4]]
    # shift2 = [A[k+2], A[k+3], A[k+4], A[k+5]]
    pshufd xmm3, xmm0, 0xEE      # [A[k+2], A[k+3], A[k+2], A[k+3]]
    pshufd xmm5, xmm1, 0x40      # [A[k+4], A[k+4], A[k+4], A[k+5]]
    pblendd xmm3, xmm5, 0xF0     # [A[k+2], A[k+3], A[k+4], A[k+5]]
    # result = (shift0 + shift1 + shift2) / 3
    addpd  xmm4, xmm0, xmm2
    addpd  xmm4, xmm4, xmm3
    divpd  xmm4, xmm4, [.Lthree]
    movupd [rdx], xmm4
    add    rsi, 32
    add    rdx, 32
    dec    rax
    jnz    .a2b_vec

.a2b_tail:
    mov    rax, r15
    jz     .pass2
.a2b_scalar:
    movsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
    addsd  xmm0, [rsi + 16]
    divsd  xmm0, [.Lthree]
    movsd  [rdx], xmm0
    add    rsi, 8
    add    rdx, 8
    dec    rax
    jnz    .a2b_scalar

    # ===== Pass 2: B -> A =====
.pass2:
    lea    rsi, [r13]          # src = B[0]
    lea    rdx, [r12 + 8]     # dst = A[1]
    mov    rax, rbx
    jz     .b2a_tail
.b2a_vec:
    movupd xmm0, [rsi]
    movupd xmm1, [rsi + 32]
    pshufd xmm2, xmm0, 0xF9
    pshufd xmm5, xmm1, 0x00
    pblendd xmm2, xmm5, 0xC0
    pshufd xmm3, xmm0, 0xEE
    pshufd xmm5, xmm1, 0x40
    pblendd xmm3, xmm5, 0xF0
    addpd  xmm4, xmm0, xmm2
    addpd  xmm4, xmm4, xmm3
    divpd  xmm4, xmm4, [.Lthree]
    movupd [rdx], xmm4
    add    rsi, 32
    add    rdx, 32
    dec    rax
    jnz    .b2a_vec

.b2a_tail:
    mov    rax, r15
    jz     .end_outer
.b2a_scalar:
    movsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
    addsd  xmm0, [rsi + 16]
    divsd  xmm0, [.Lthree]
    movsd  [rdx], xmm0
    add    rsi, 8
    add    rdx, 8
    dec    rax
    jnz    .b2a_scalar

.end_outer:
    dec    rdi
    jnz    .outer

    pop    r15
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
    .size jacobi1d, .-jacobi1d
