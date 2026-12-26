.text
.globl syrk
syrk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    mov r12, rdi    # r12 = n
    mov r13, rsi    # r13 = m
    mov r14, rdx    # r14 = C
    mov r15, rcx    # r15 = A

    # Broadcast alpha and beta to all lanes of ymm0/ymm1
    vbroadcastsd ymm0, xmm0
    vbroadcastsd ymm1, xmm1

    xor r8, r8      # i = 0

.L_row_loop:
    cmp r8, r12
    jge .L_done

    # row pointer for A[i]
    mov rax, r8
    imul rax, r13
    lea r9, [r15 + rax*8]     # r9 = A + i*m*8

    xor r11, r11    # j = 0

.L_col_loop:
    cmp r11, r8
    jg .L_next_row

    # row pointer for A[j]
    mov rax, r11
    imul rax, r13
    lea rsi, [r15 + rax*8]    # rsi = A + j*m*8

    # dot accumulator in ymm4
    vxorpd ymm4, ymm4, ymm4

    xor r10, r10    # k = 0

.L_vec_dot:
    mov rax, r13
    sub rax, r10
    cmp rax, 8
    jl .L_half_dot

    vmovupd ymm2, [r9 + r10*8]
    vmovupd ymm3, [rsi + r10*8]
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm4, ymm4, ymm2

    add r10, 8
    jmp .L_vec_dot

.L_half_dot:
    mov rax, r13
    sub rax, r10
    cmp rax, 4
    jl .L_scal_dot

    vmovupd xmm2, [r9 + r10*8]
    vmovupd xmm3, [rsi + r10*8]
    vmulpd xmm2, xmm2, xmm3
    vaddpd xmm4, xmm4, xmm2

    add r10, 4
    jmp .L_scal_dot

.L_scal_dot:
    cmp r10, r13
    jge .L_dot_done

    vmovsd xmm2, [r9 + r10*8]
    vmovsd xmm3, [rsi + r10*8]
    vmulsd xmm2, xmm2, xmm3
    vaddsd xmm4, xmm4, xmm2

    inc r10
    jmp .L_scal_dot

.L_dot_done:
    # Horizontal sum ymm4 -> xmm4
    vextractf128 xmm6, ymm4, 1
    vaddpd xmm4, xmm4, xmm6
    vunpckhpd xmm6, xmm4, xmm4
    vaddsd xmm4, xmm4, xmm6

    # Load C[i,j]  (row-major: index i*n + j)
    mov rax, r8
    imul rax, r12
    add rax, r11
    lea rdx, [r14 + rax*8]
    vmovsd xmm3, [rdx]

    # C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd xmm2, xmm4, xmm0
    vmulsd xmm3, xmm3, xmm1
    vaddsd xmm3, xmm3, xmm2
    vmovsd [rdx], xmm3

    inc r11
    jmp .L_col_loop

.L_next_row:
    inc r8
    jmp .L_row_loop

.L_done:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
