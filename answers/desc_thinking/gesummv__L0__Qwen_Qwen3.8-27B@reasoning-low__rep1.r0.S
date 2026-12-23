    .globl gesummv
    .type gesummv, @function
    .section .note.GNU-stack,"",@progbits

gesummv:
    push   rbx
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 16

    movsd  [rsp], rsd            # save alpha
    movsd  [rsp+8], rsi          # save beta

    mov    rbp, rdi              # rbp = n
    mov    r12, rdx              # r12 = A
    mov    r13, rcx              # r13 = B
    mov    r14, r8               # r14 = tmp
    mov    r15, r9               # r15 = x
    mov    rbx, [rsp+72]         # rbx = y

    xor    eax, eax              # i = 0

.Louter:
    cmp    rax, rbp
    jge    .Ldone

    imul   r10, rax, rbp         # r10 = i * n
    shl    r10, 3                # r10 = i * n * 8 (byte offset)
    lea    rdx, [r12 + r10]     # rdx = &A[i*n]
    lea    rcx, [r13 + r10]     # rcx = &B[i*n]
    mov    r9, r15               # r9 = x pointer

    vpxor  ymm0, ymm0, ymm0     # tmp accumulator = 0
    vpxor  ymm1, ymm1, ymm1     # y accumulator = 0

    mov    rsi, rbp
    mov    r10, rsi
    and    r10, r10, 3          # r10 = n % 4
    sub    rsi, r10             # rsi = n - (n%4)

    test   rsi, rsi
    jz     .Lscalar_rem

.Linner:
    vmovupd ymm2, [rdx]
    vmovupd ymm3, [rcx]
    vmovupd ymm4, [r9]
    vmulpd  ymm2, ymm2, ymm4
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm3, ymm3, ymm4
    vaddpd  ymm1, ymm1, ymm3
    add     rdx, 32
    add     rcx, 32
    add     r9, 32
    sub     rsi, 4
    jnz     .Linner

.Lscalar_rem:
    test   r10, r10
    jz     .Lhsum

    mov    r11, r10
.Lscalar_loop:
    vmovsd  xmm2, [rdx]
    vmovsd  xmm3, [rcx]
    vmovsd  xmm4, [r9]
    vmulsd  xmm2, xmm2, xmm4
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm3, xmm3, xmm4
    vaddsd  xmm1, xmm1, xmm3
    add     rdx, 8
    add     rcx, 8
    add     r9, 8
    dec     r11
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 -> scalar in lower 64 bits of xmm0
    vmovhpd  xmm2, ymm0
    vaddpd   xmm0, xmm0, xmm2
    vmovapd  xmm3, xmm0
    vpshufd  xmm3, xmm3, 0x31
    vaddpd   xmm0, xmm0, xmm3

    # Horizontal sum of ymm1 -> scalar in lower 64 bits of xmm1
    vmovhpd  xmm2, ymm1
    vaddpd   xmm1, xmm1, xmm2
    vmovapd  xmm3, xmm1
    vpshufd  xmm3, xmm3, 0x31
    vaddpd   xmm1, xmm1, xmm3

    # y[i] = alpha * tmp_sum + beta * y_sum
    vmulsd   xmm2, xmm0, [rsp]
    vmulsd   xmm3, xmm1, [rsp+8]
    vaddsd   xmm2, xmm2, xmm3

    movsd    [rbx + rax*8], xmm2   # y[i] = result
    movsd    [r14 + rax*8], xmm0   # tmp[i] = tmp_sum

    inc      rax
    jmp      .Louter

.Ldone:
    vzeroupper
    add    rsp, 16
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret

    .size gesummv, .-gesummv
