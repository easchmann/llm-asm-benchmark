    .globl bicg
    .type bicg, @function
    .size bicg, .-bicg

bicg:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Save arguments to callee-saved registers
    mov r12, rdi          # r12 = m
    mov r13, rsi          # r13 = n
    mov r14, rdx          # r14 = A
    mov r15, rcx          # r15 = s
    mov rbx, r8           # rbx = q
    mov rdx, r9           # rdx = p
    mov rsi, [rsp+56]     # rsi = r (7th arg)

    # === Zero s[0..m-1] ===
    vxorps ymm0, ymm0, ymm0
    mov r8, r15
    mov r10, r12
.zero_vec:
    cmp r10, 4
    jb .zero_tail
    vmovupd [r8], ymm0
    add r8, 32
    sub r10, 4
    jmp .zero_vec
.zero_tail:
    jz .row_loop
.zero_tail1:
    movsd [r8], xmm0
    add r8, 8
    dec r10
    jnz .zero_tail1

    # === Main loop over rows ===
    xor r11, r11          # r11 = i
.row_loop:
    cmp r11, r13
    jge .done

    # Load r[i] and broadcast to ymm1
    movsd xmm1, [rsi + r11*8]
    vbroadcastsd ymm1, xmm1

    # Reset dot-product accumulator
    vxorps ymm0, ymm0, ymm0

    # Compute &A[i*m]
    imul r11, r12, rax    # rax = i * m
    shl rax, 3            # rax = i * m * 8
    lea rax, [r14 + rax]  # rax = &A[i*m]

    mov rcx, rdx          # rcx = p
    mov r8, r15           # r8 = s
    mov r10, r12          # r10 = remaining elements

    # Vectorized inner loop (4 doubles at a time)
.inner_vec:
    cmp r10, 4
    jb .inner_scalar
    vmovupd ymm2, [rax]
    vmovupd ymm3, [rcx]
    vmulpd  ymm3, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm3
    vmovupd ymm4, [r8]
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm4, ymm4, ymm3
    vmovupd [r8], ymm4
    add rax, 32
    add rcx, 32
    add r8, 32
    sub r10, 4
    jmp .inner_vec

    # Scalar tail (0-3 remaining elements)
.inner_scalar:
    jz .horiz_sum
.inner_scalar1:
    movsd xmm2, [rax]
    movsd xmm3, [rcx]
    mulsd xmm3, xmm2       # xmm3 = p[j] * A[i][j]
    addsd xmm0, xmm3       # dot += A[i][j] * p[j]
    mulsd xmm2, xmm1       # xmm2 = A[i][j] * r[i]
    movsd xmm4, [r8]
    addsd xmm4, xmm2       # s[j] += r[i] * A[i][j]
    movsd [r8], xmm4
    add rax, 8
    add rcx, 8
    add r8, 8
    dec r10
    jnz .inner_scalar1

    # Horizontal sum of ymm0 into q[i]
.horiz_sum:
    vextractf128 xmm2, ymm0, 1
    vaddpd xmm0, xmm0, xmm2
    vshufpd xmm0, xmm2, 1
    vaddsd xmm0, xmm2, xmm0
    movsd [rbx + r11*8], xmm0

    inc r11
    jmp .row_loop

.done:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
