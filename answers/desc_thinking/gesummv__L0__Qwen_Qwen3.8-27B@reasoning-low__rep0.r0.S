    .text
    .globl gesummv
    .type gesummv, @function
    .size gesummv, . - gesummv

gesummv:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 16
    movsd  [rsp+0], xmm0       ; save alpha
    movsd  [rsp+8], xmm1       ; save beta

    mov    r12, rdi            ; r12 = n
    mov    r13, rsi            ; r13 = A
    mov    r14, rdx            ; r14 = B
    mov    rbx, rcx            ; rbx = tmp
    mov    r15, r8             ; r15 = x
                                ; r9 = y

    test   r12, r12
    jle    .Ldone

.Louter:
    mov    rax, r13            ; rax = A row pointer
    mov    rcx, r14            ; rcx = B row pointer
    mov    rdx, r15            ; rdx = x pointer
    mov    rsi, r12            ; rsi = n

    vpxor  ymm0, ymm0, ymm0
    vpxor  ymm1, ymm1, ymm1
    vpxor  ymm2, ymm2, ymm2
    vpxor  ymm3, ymm3, ymm3

    mov    r8, rsi
    shr    r8, 3
    and    rsi, 7

    test   r8, r8
    jz     .Ltail

.Linner:
    vmovupd ymm4, [rax]
    vmulpd  ymm4, [rdx]
    vaddpd  ymm0, ymm0, ymm4

    vmovupd ymm4, [rcx]
    vmulpd  ymm4, [rdx]
    vaddpd  ymm2, ymm2, ymm4

    vmovupd ymm4, [rax+32]
    vmulpd  ymm4, [rdx+32]
    vaddpd  ymm1, ymm1, ymm4

    vmovupd ymm4, [rcx+32]
    vmulpd  ymm4, [rdx+32]
    vaddpd  ymm3, ymm3, ymm4

    add    rax, 64
    add    rcx, 64
    add    rdx, 64
    dec    r8
    jnz    .Linner

.Ltail:
    test   rsi, rsi
    jz     .Lsum

.Ltail_iter:
    movsd  xmm4, [rax]
    mulsd  xmm4, [rdx]
    addsd  xmm0, xmm0, xmm4

    movsd  xmm4, [rcx]
    mulsd  xmm4, [rdx]
    addsd  xmm2, xmm2, xmm4

    add    rax, 8
    add    rcx, 8
    add    rdx, 8
    dec    rsi
    jnz    .Ltail_iter

.Lsum:
    ; Horizontal sum of A dot product (ymm0 + ymm1)
    vaddpd  ymm0, ymm0, ymm1
    vmovhps xmm1, ymm0
    vaddpd  xmm0, xmm0, xmm1
    movhlps xmm1, xmm0
    vhaddpd xmm0, xmm0, xmm1
    movhlps xmm1, xmm0
    vaddsd  xmm0, xmm0, xmm1

    ; Horizontal sum of B dot product (ymm2 + ymm3)
    vaddpd  ymm2, ymm2, ymm3
    vmovhps xmm3, ymm2
    vaddpd  xmm2, xmm2, xmm3
    movhlps xmm3, xmm2
    vhaddpd xmm2, xmm2, xmm3
    movhlps xmm3, xmm2
    vaddsd  xmm2, xmm2, xmm3

    ; y[i] = alpha * A_sum + beta * B_sum
    movsd   xmm4, [rsp+0]
    mulsd   xmm4, xmm0

    movsd   xmm5, [rsp+8]
    mulsd   xmm5, xmm2
    addsd   xmm4, xmm5

    movsd   [r9], xmm4         ; store y[i]
    movsd   [rbx], xmm0        ; store tmp[i]

    ; Advance to next row
    mov     rax, r12
    shl     rax, 3
    add     r13, rax
    add     r14, rax
    add     r9, 8
    add     rbx, 8
    dec     r12
    jnz     .Louter

.Ldone:
    vzeroupper
    add    rsp, 16
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret

    .section .note.GNU-stack,"",@progbits
