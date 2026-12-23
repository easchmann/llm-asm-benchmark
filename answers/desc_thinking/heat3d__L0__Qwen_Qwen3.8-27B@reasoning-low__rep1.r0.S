    .section .rodata
    .align 32
.LC_q:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

    .text
    .globl heat3d
heat3d:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   rbp

    mov    r12, rdi        # tsteps
    mov    r13, rsi        # n
    mov    r14, rdx        # A
    mov    r15, rcx        # B

    # i_stride = n*n*8 bytes
    mov    rax, r13
    imul   rax, r13
    shl    rax, 3
    mov    rbx, rax

    # j_stride = n*8 bytes
    mov    rax, r13
    shl    rax, 3
    mov    rbp, rax

    # Load 0.125 constant
    vmovupd [rip + .LC_q], ymm0

.t_loop:
    # ===== Sweep 1: read A, write B =====
    lea    r8,  [r14 + rbx + rbp + 8]
    lea    r9,  [r15 + rbx + rbp + 8]

    mov    rsi, r13
    sub    rsi, 2

.i1:
    mov    rdx, r13
    sub    rdx, 2

.j1:
    mov    rcx, r13
    sub    rcx, 2

    mov    rax, rcx
    shr    rax, 3
    and    rcx, 7

    test   rax, rax
    jz     .k1_tail

.k1_avx:
    vmovupd [r8], ymm1
    vmovupd [r8 + rbx], ymm2
    vmovupd [r8 - rbx], ymm3
    vmovupd [r8 + rbp], ymm4
    vmovupd [r8 - rbp], ymm5
    vmovupd [r8 + 8], ymm6
    vmovupd [r8 - 8], ymm7

    vaddpd  ymm1, ymm1, ymm1
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vaddpd  ymm1, ymm1, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm1, ymm1, ymm6
    vaddpd  ymm1, ymm1, ymm7
    vmulpd  ymm1, ymm1, ymm0

    vmovupd ymm1, [r9]

    add     r8, 64
    add     r9, 64
    dec     rax
    jnz     .k1_avx

.k1_tail:
    test   rcx, rcx
    jz     .j1_adv

.k1t:
    movsd   [r8], xmm1
    movsd   [r8 + rbx], xmm2
    movsd   [r8 - rbx], xmm3
    movsd   [r8 + rbp], xmm4
    movsd   [r8 - rbp], xmm5
    movsd   [r8 + 8], xmm6
    movsd   [r8 - 8], xmm7

    addsd   xmm1, xmm1
    addsd   xmm1, xmm2
    addsd   xmm1, xmm3
    addsd   xmm1, xmm4
    addsd   xmm1, xmm5
    addsd   xmm1, xmm6
    addsd   xmm1, xmm7
    mulsd   xmm1, xmm0

    movsd   xmm1, [r9]

    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .k1t

.j1_adv:
    add     r8, rbp
    add     r9, rbp
    dec     rdx
    jnz     .j1

    add     r8, rbx
    add     r9, rbx
    dec    rsi
    jnz     .i1

    # ===== Sweep 2: read B, write A =====
    lea    r8,  [r15 + rbx + rbp + 8]
    lea    r9,  [r14 + rbx + rbp + 8]

    mov    rsi, r13
    sub    rsi, 2

.i2:
    mov    rdx, r13
    sub    rdx, 2

.j2:
    mov    rcx, r13
    sub    rcx, 2

    mov    rax, rcx
    shr    rax, 3
    and    rcx, 7

    test   rax, rax
    jz     .k2_tail

.k2_avx:
    vmovupd [r8], ymm1
    vmovupd [r8 + rbx], ymm2
    vmovupd [r8 - rbx], ymm3
    vmovupd [r8 + rbp], ymm4
    vmovupd [r8 - rbp], ymm5
    vmovupd [r8 + 8], ymm6
    vmovupd [r8 - 8], ymm7

    vaddpd  ymm1, ymm1, ymm1
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vaddpd  ymm1, ymm1, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm1, ymm1, ymm6
    vaddpd  ymm1, ymm1, ymm7
    vmulpd  ymm1, ymm1, ymm0

    vmovupd ymm1, [r9]

    add     r8, 64
    add     r9, 64
    dec     rax
    jnz     .k2_avx

.k2_tail:
    test   rcx, rcx
    jz     .j2_adv

.k2t:
    movsd   [r8], xmm1
    movsd   [r8 + rbx], xmm2
    movsd   [r8 - rbx], xmm3
    movsd   [r8 + rbp], xmm4
    movsd   [r8 - rbp], xmm5
    movsd   [r8 + 8], xmm6
    movsd   [r8 - 8], xmm7

    addsd   xmm1, xmm1
    addsd   xmm1, xmm2
    addsd   xmm1, xmm3
    addsd   xmm1, xmm4
    addsd   xmm1, xmm5
    addsd   xmm1, xmm6
    addsd   xmm1, xmm7
    mulsd   xmm1, xmm0

    movsd   xmm1, [r9]

    add     r8, 8
    add     r9, 8
    dec     rcx
    jnz     .k2t

.j2_adv:
    add     r8, rbp
    add     r9, rbp
    dec     rdx
    jnz     .j2

    add     r8, rbx
    add     r9, rbx
    dec    rsi
    jnz     .i2

    dec    r12
    jnz    .t_loop

    pop    rbp
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret
