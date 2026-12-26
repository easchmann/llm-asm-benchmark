    .globl syrk
    .type syrk, @function

syrk:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = m
    mov r14, rdx          # r14 = C
    mov r15, rcx          # r15 = A
    movsd xmm2, xmm0      # xmm2 = alpha
    movsd xmm3, xmm1      # xmm3 = beta

    xor rax, rax          # i = 0

.i_loop:
    cmp rax, r12
    jge .done

    # r8 = &C[i][0] = C + i*n*8
    mov rcx, rax
    imul rcx, r12
    lea r8, [r14 + rcx*8]

    # r9 = &A[i][0] = A + i*m*8
    mov rcx, rax
    imul rcx, r13
    lea r9, [r15 + rcx*8]

    xor rbx, rbx          # j = 0

.j_loop:
    cmp rbx, rax          # j <= i ?
    jg .next_i

    # r10 = &A[j][0] = A + j*m*8
    mov rcx, rbx
    imul rcx, r13
    lea r10, [r15 + rcx*8]

    # --- Vectorized dot product of A[i] (r9) and A[j] (r10), length m ---
    vpxor ymm6, ymm6, ymm6
    xor rcx, rcx

    mov r11, r13
    shr r11, 2            # r11 = m / 4

.dot_vec:
    test r11, r11
    jz .dot_tail
    vvmovupd ymm0, [r9 + rcx]
    vmulpd ymm0, [r10 + rcx]
    vaddpd ymm6, ymm6, ymm0
    add rcx, 32
    dec r11
    jmp .dot_vec

.dot_tail:
    mov r11, r13
    and r11, 3            # r11 = m % 4
    test r11, r11
    jz .dot_done

.dot_scalar:
    dec r11
    movsd xmm0, [r9 + rcx]
    mulsd xmm0, [r10 + rcx]
    vaddsd xmm0, ymm6, ymm6
    add rcx, 8
    test r11, r11
    jnz .dot_scalar

.dot_done:
    # Horizontal sum of ymm6: e0+e1+e2+e3
    movapd xmm4, xmm6
    vextractf128 xmm5, ymm6, 1
    vaddpd xmm4, xmm4, xmm5
    vhaddpd xmm4, xmm4, xmm4

    # C[i][j] = beta * C[i][j] + alpha * dot
    lea r11, [r8 + rbx*8]
    movsd xmm5, [r11]
    vmulsd xmm5, xmm5, xmm3
    vmulsd xmm4, xmm4, xmm2
    vaddsd xmm5, xmm5, xmm4
    movsd [r11], xmm5

    inc rbx
    jmp .j_loop

.next_i:
    inc rax
    jmp .i_loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size syrk, .-syrk
