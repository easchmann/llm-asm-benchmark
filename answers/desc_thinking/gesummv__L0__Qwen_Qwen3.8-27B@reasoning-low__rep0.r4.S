.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, $120

    # Save callee-saved XMM registers (xmm0-xmm6)
    movaps (rsp+0),   xmm0
    movaps (rsp+16),  xmm1
    movaps (rsp+32),  xmm2
    movaps (rsp+48),  xmm3
    movaps (rsp+64),  xmm4
    movaps (rsp+80),  xmm5
    movaps (rsp+96),  xmm6

    mov    r12, rdi          # r12 = n
    mov    r13, rsi          # r13 = A
    mov    r14, rdx          # r14 = B
    mov    rbx, rcx          # rbx = tmp
    mov    r15, r8           # r15 = x
                              # r9 = y

    test   r12, r12
    jle    .Ldone

.Louter:
    mov    rax, r13          # rax = A row pointer
    mov    rcx, r14          # rcx = B row pointer
    mov    rdx, r15          # rdx = x pointer
    mov    rsi, r12          # rsi = n

    vpxor  ymm0, ymm0, ymm0
    vpxor  ymm1, ymm1, ymm1
    vpxor  ymm2, ymm2, ymm2
    vpxor  ymm3, ymm3, ymm3

    mov    r8, rsi
    shr    r8, $3
    and    rsi, $7

    test   r8, r8
    jz     .Ltail

.Linner:
    vmovupd ymm4, (rax)
    vmulpd  ymm4, (rdx)
    vaddpd  ymm0, ymm0, ymm4

    vmovupd ymm4, (rcx)
    vmulpd  ymm4, (rdx)
    vaddpd  ymm2, ymm2, ymm4

    vmovupd ymm4, (rax+32)
    vmulpd  ymm4, (rdx+32)
    vaddpd  ymm1, ymm1, ymm4

    vmovupd ymm4, (rcx+32)
    vmulpd  ymm4, (rdx+32)
    vaddpd  ymm3, ymm3, ymm4

    add    rax, $64
    add    rcx, $64
    add    rdx, $64
    dec    r8
    jnz    .Linner

.Ltail:
    xorpd  xmm4, xmm4        # tail accumulator for A
    xorpd  xmm5, xmm5        # tail accumulator for B

    test   rsi, rsi
    jz     .Lsum

.Ltail_iter:
    movsd  xmm6, (rax)
    mulsd  xmm6, (rdx)
    addsd  xmm4, xmm6

    movsd  xmm6, (rcx)
    mulsd  xmm6, (rdx)
    addsd  xmm5, xmm6

    add    rax, $8
    add    rcx, $8
    add    rdx, $8
    dec    rsi
    jnz    .Ltail_iter

.Lsum:
    # Horizontal sum of A dot product: sum(ymm0) + sum(ymm1)
    vaddpd  ymm0, ymm0, ymm1
    vextractf128 xmm1, ymm0, $1
    vaddpd  xmm0, xmm0, xmm1
    unpckhpd xmm1, xmm0
    addsd   xmm0, xmm1
    # Add tail contribution
    addsd   xmm0, xmm4

    # Horizontal sum of B dot product: sum(ymm2) + sum(ymm3)
    vaddpd  ymm2, ymm2, ymm3
    vextractf128 xmm3, ymm2, $1
    vaddpd  xmm2, xmm2, xmm3
    unpckhpd xmm3, xmm2
    addsd   xmm2, xmm3
    # Add tail contribution
    addsd   xmm2, xmm5

    # y[i] = alpha * A_sum + beta * B_sum
    # alpha saved at (rsp+0) low 8 bytes, beta at (rsp+16) low 8 bytes
    movsd   xmm4, (rsp+0)
    mulsd   xmm4, xmm0

    movsd   xmm5, (rsp+16)
    mulsd   xmm5, xmm2
    addsd   xmm4, xmm5

    movsd   (r9), xmm4         # store y[i]
    movsd   (rbx), xmm0        # store tmp[i]

    # Advance to next row
    mov     rax, r12
    shl     rax, $3
    add     r13, rax
    add     r14, rax
    add     r9, $8
    add     rbx, $8
    dec     r12
    jnz     .Louter

.Ldone:
    vzeroupper
    # Restore callee-saved XMM registers
    movaps xmm0, (rsp+0)
    movaps xmm1, (rsp+16)
    movaps xmm2, (rsp+32)
    movaps xmm3, (rsp+48)
    movaps xmm4, (rsp+64)
    movaps xmm5, (rsp+80)
    movaps xmm6, (rsp+96)
    add    rsp, $120
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret

.size gesummv, . - gesummv
.section .note.GNU-stack,"",@progbits
