.code64
.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 16
.Lthree4:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree:
    .double 3.0
.Lmask_lo3:
    .long 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0x00000000
.Lmask_hi1:
    .long 0x00000000, 0x00000000, 0x00000000, 0xFFFFFFFF
.Lmask_lo2:
    .long 0xFFFFFFFF, 0xFFFFFFFF, 0x00000000, 0x00000000
.Lmask_hi2:
    .long 0x00000000, 0x00000000, 0xFFFFFFFF, 0xFFFFFFFF

.text

jacobi1d:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdx            # r12 = A
    mov    r13, rcx            # r13 = B

    # count = n - 2
    lea    r15, [rsi - 2]
    # rbx = count >> 2 (full groups of 4)
    mov    rbx, r15
    shr    rbx, 2
    # r14 = count & 3 (remainder)
    mov    r14, r15
    and    r14, 3

    # Prevent out-of-bounds read: if remainder is 0 and rbx > 0,
    # move one group of 4 to the scalar tail
    test   r14, r14
    jnz    .skip_fix
    test   rbx, rbx
    jz     .skip_fix
    dec    rbx
    mov    r14, 4

.skip_fix:

    movupd xmm5, [.Lthree4]    # [3.0, 3.0, 3.0, 3.0]

.outer:
    # ===== Pass 1: A -> B =====
    lea    rsi, [r12 + 8]     # &A[1]
    lea    rdx, [r13 + 8]     # &B[1]
    mov    rax, rbx
    jz     .a2b_tail

.a2b_vec:
    movupd xmm0, [rsi - 8]    # [A[k-1], A[k], A[k+1], A[k+2]]
    movupd xmm1, [rsi + 16]   # [A[k+2], A[k+3], A[k+4], A[k+5]]

    # "mid" = [A[k], A[k+1], A[k+2], A[k+3]]
    pshufd xmm2, xmm0, 0x39   # [A[k], A[k+1], A[k+2], *]
    pshufd xmm3, xmm1, 0x55   # [A[k+3], A[k+3], A[k+3], A[k+3]]
    andps  xmm2, [.Lmask_lo3] # [A[k], A[k+1], A[k+2], 0]
    andps  xmm3, [.Lmask_hi1] # [0, 0, 0, A[k+3]]
    orps   xmm2, xmm3         # "mid"

    # "right" = [A[k+1], A[k+2], A[k+3], A[k+4]]
    pshufd xmm3, xmm0, 0xFE   # [A[k+1], A[k+2], *, *]
    pshufd xmm4, xmm1, 0x94   # [*, *, A[k+3], A[k+4]]
    andps  xmm3, [.Lmask_lo2] # [A[k+1], A[k+2], 0, 0]
    andps  xmm4, [.Lmask_hi2] # [0, 0, A[k+3], A[k+4]]
    orps   xmm3, xmm4         # "right"

    # "left" = xmm0 = [A[k-1], A[k], A[k+1], A[k+2]] (already loaded)

    # result = (left + mid + right) / 3
    addpd  xmm0, xmm2
    addpd  xmm0, xmm3
    divpd  xmm0, xmm5
    movupd [rdx], xmm0

    add    rsi, 32
    add    rdx, 32
    dec    rax
    jnz    .a2b_vec

.a2b_tail:
    mov    rax, r14
    jz     .pass2
.a2b_scalar:
    movsd  xmm0, [rsi - 8]
    addsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
    divsd  xmm0, [.Lthree]
    movsd  [rdx], xmm0
    add    rsi, 8
    add    rdx, 8
    dec    rax
    jnz    .a2b_scalar

    # ===== Pass 2: B -> A =====
.pass2:
    lea    rsi, [r13 + 8]     # &B[1]
    lea    rdx, [r12 + 8]     # &A[1]
    mov    rax, rbx
    jz     .b2a_tail

.b2a_vec:
    movupd xmm0, [rsi - 8]
    movupd xmm1, [rsi + 16]

    pshufd xmm2, xmm0, 0x39
    pshufd xmm3, xmm1, 0x55
    andps  xmm2, [.Lmask_lo3]
    andps  xmm3, [.Lmask_hi1]
    orps   xmm2, xmm3

    pshufd xmm3, xmm0, 0xFE
    pshufd xmm4, xmm1, 0x94
    andps  xmm3, [.Lmask_lo2]
    andps  xmm4, [.Lmask_hi2]
    orps   xmm3, xmm4

    addpd  xmm0, xmm2
    addpd  xmm0, xmm3
    divpd  xmm0, xmm5
    movupd [rdx], xmm0

    add    rsi, 32
    add    rdx, 32
    dec    rax
    jnz    .b2a_vec

.b2a_tail:
    mov    rax, r14
    jz     .end_outer
.b2a_scalar:
    movsd  xmm0, [rsi - 8]
    addsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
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
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
    .size jacobi1d, .-jacobi1d
