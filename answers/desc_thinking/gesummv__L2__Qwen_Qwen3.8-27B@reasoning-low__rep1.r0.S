    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # System V AMD64 ABI arguments:
    #   rdi  = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi  = A
    #   rdx  = B
    #   rcx  = tmp
    #   r8   = x
    #   r9   = y

    mov r12, rsi             # r12 = A base
    mov r13, rdx             # r13 = B base
    mov r14, rcx             # r14 = tmp
    mov r15, r8              # r15 = x
    mov rbx, r9              # rbx = y

    movapd xmm2, xmm0        # xmm2 = alpha
    movapd xmm3, xmm1        # xmm3 = beta

    # Row stride in bytes = n * 8
    mov rax, rdi
    shl rax, 3
    mov r11, rax             # r11 = n * 8

    xor r10, r10             # row index i = 0

.outer_loop:
    # r12 = &A[i,0], r13 = &B[i,0]
    mov rsi, r12             # inner-loop A pointer
    mov rdx, r13             # inner-loop B pointer
    mov rcx, r15             # inner-loop x pointer

    vxorps ymm4, ymm4        # vector accumulator for A dot x
    vxorps ymm5, ymm5        # vector accumulator for B dot x
    vxorps xmm6, xmm6        # scalar remainder accumulator for A
    vxorps xmm7, xmm7        # scalar remainder accumulator for B

    mov rax, rdi             # j count = n

    cmp rax, 4
    jl  .rem_start

.inner_main:
    vmovupd ymm8,  [rsi]     # A[j..j+3]
    vmovupd ymm9,  [rdx]     # B[j..j+3]
    vmovupd ymm10, [rcx]     # x[j..j+3]

    vmulpd ymm8, ymm8, ymm10
    vmulpd ymm9, ymm9, ymm10

    vaddpd ymm4, ymm4, ymm8
    vaddpd ymm5, ymm5, ymm9

    add rsi, 32
    add rdx, 32
    add rcx, 32
    sub rax, 4

    cmp rax, 4
    jge .inner_main

    jmp .inner_done

.rem_start:
    test rax, rax
    jz   .inner_done

.rem_loop:
    movsd xmm8,  [rsi]
    movsd xmm9,  [rdx]
    movsd xmm10, [rcx]

    mulsd xmm8, xmm10        # A[j] * x[j]
    mulsd xmm9, xmm10        # B[j] * x[j]

    addsd xmm6, xmm8
    addsd xmm7, xmm9

    add rsi, 8
    add rdx, 8
    add rcx, 8
    dec rax
    jnz .rem_loop

.inner_done:
    # Reduce ymm4 to scalar: sum of 4 lanes
    vextractf128 xmm8, ymm4, 1
    addpd  xmm8, xmm4
    movhlps xmm9, xmm8
    addsd  xmm8, xmm9
    addsd  xmm8, xmm6        # xmm8[0] = dot_a

    # Reduce ymm5 to scalar: sum of 4 lanes
    vextractf128 xmm9, ymm5, 1
    addpd  xmm9, xmm5
    movhlps xmm10, xmm9
    addsd  xmm9, xmm10
    addsd  xmm9, xmm7        # xmm9[0] = dot_b

    # tmp[i] = dot_a
    movsd [r14 + r10*8], xmm8

    # y[i] = alpha * dot_a + beta * dot_b
    movsd xmm10, xmm2
    mulsd xmm10, xmm8        # alpha * dot_a
    movsd xmm11, xmm3
    mulsd xmm11, xmm9        # beta * dot_b
    addsd xmm10, xmm11       # alpha*dot_a + beta*dot_b
    movsd [rbx + r10*8], xmm10

    # Advance to next row
    add r12, r11
    add r13, r11
    inc r10
    cmp r10, rdi
    jl  .outer_loop

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size gesummv, .-gesummv
