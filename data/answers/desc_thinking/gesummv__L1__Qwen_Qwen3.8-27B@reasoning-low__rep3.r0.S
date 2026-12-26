.text
.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

gesummv:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov    r12, rdi        # r12 = n
    mov    r13, rsi        # r13 = A (row pointer)
    mov    r14, rdx        # r14 = B (row pointer)
    mov    r15, rcx        # r15 = tmp (element pointer)
    mov    rbx, r9         # rbx = y (element pointer)
    mov    r10, r8         # r10 = x (fixed base)

    # xmm0 = alpha, xmm1 = beta (preserved)
    imul   r11, r12, 8     # r11 = n * 8 (row stride in bytes)

    mov    rax, r12        # outer loop counter = n

outer_loop:
    test   rax, rax
    je     done

    dec    rax

    # Accumulators
    vxorpd ymm2, ymm2, ymm2   # accA
    vxorpd ymm3, ymm3, ymm3   # accB

    mov    rsi, r10          # rsi = x pointer
    mov    rcx, r12
    shr    rcx, 2            # rcx = n / 4

inner_4:
    test   rcx, rcx
    je     inner_tail

    vmovupd ymm4, [r13]
    vmovupd ymm5, [r14]
    vmulpd  ymm4, ymm4, [rsi]
    vmulpd  ymm5, ymm5, [rsi]
    vaddpd  ymm2, ymm2, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add    r13, 32
    add    r14, 32
    add    rsi, 32
    dec    rcx
    jmp    inner_4

inner_tail:
    mov    rcx, r12
    and    rcx, 3

inner_scalar:
    test   rcx, rcx
    je     inner_done

    vmovsd  xmm4, [r13]
    vmulsd  xmm4, xmm4, [rsi]
    vaddsd  xmm2, xmm2, xmm4

    vmovsd  xmm5, [r14]
    vmulsd  xmm5, xmm5, [rsi]
    vaddsd  xmm3, xmm3, xmm5

    add    r13, 8
    add    r14, 8
    add    rsi, 8
    dec    rcx
    jmp    inner_scalar

inner_done:
    # Horizontal sum of accA (ymm2) -> xmm4[0]
    vmovhi_pd xmm4, ymm2
    vaddpd    xmm4, xmm4, xmm2
    vhaddpd   xmm4, xmm4, xmm4

    # Horizontal sum of accB (ymm3) -> xmm5[0]
    vmovhi_pd xmm5, ymm3
    vaddpd    xmm5, xmm5, xmm3
    vhaddpd   xmm5, xmm5, xmm5

    # Store tmp[i]
    movsd    [r15], xmm4

    # y[i] = alpha * tmp[i] + beta * dot(B_row, x)
    mulsd    xmm4, xmm0          # alpha * tmp[i]
    mulsd    xmm5, xmm1          # beta * B_dot
    addsd    xmm4, xmm4, xmm5
    movsd    [rbx], xmm4

    # Advance to next row
    add    r13, r11
    add    r14, r11
    add    r15, 8
    add    rbx, 8

    jmp    outer_loop

done:
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
