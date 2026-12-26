	.text
	.code64
	.globl mm2
	.type mm2, @function

mm2:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp

    # Save arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    mov rbx, r9           # rbx = A
    mov r15, [rbp+32]     # r15 = D
    mov r10, [rbp+16]     # r10 = B
    mov r11, [rbp+24]     # r11 = C
    # r8 already holds tmp
    mov [rbp-48], rdi     # ni
    mov [rbp-56], rsi     # nj
    mov [rbp-64], rdx     # nk
    mov [rbp-72], rcx     # nl
    movsd [rbp-80], xmm0  # alpha
    movsd [rbp-88], xmm1  # beta

    # ========== Step 1: tmp = A * B ==========
    # A (rbx): ni x nk, B (r10): nk x nj, tmp (r8): ni x nj
    mov r12, 0
.Li_chk1:
    mov rcx, [rbp-48]
    cmp r12, rcx
    jae .Lend_i1
.Li1:
    mov r13, 0
.Lj_chk1:
    mov rcx, [rbp-56]
    cmp r13, rcx
    jae .Lend_j1
.Lj1:
    mov r14, 0
    xorpd xmm2, xmm2
.Lk_chk1:
    mov rcx, [rbp-64]
    cmp r14, rcx
    jae .Lend_k1
.Lk1:
    # A[i*nk + k]
    mov rax, r12
    mov rcx, [rbp-64]
    mul rcx
    add rax, r14
    shl rax, 3
    movsd xmm3, [rbx+rax]
    # B[k*nj + j]
    mov rax, r14
    mov rcx, [rbp-56]
    mul rcx
    add rax, r13
    shl rax, 3
    mulsd xmm3, [r10+rax]
    addsd xmm2, xmm3
    inc r14
    jmp .Lk_chk1
.Lend_k1:
    # tmp[i*nj + j] = sum
    mov rax, r12
    mov rcx, [rbp-56]
    mul rcx
    add rax, r13
    shl rax, 3
    movsd [r8+rax], xmm2
    inc r13
    jmp .Lj_chk1
.Lend_j1:
    inc r12
    jmp .Li_chk1
.Lend_i1:

    # ========== Step 2: D = alpha*(tmp*C) + beta*D ==========
    # tmp (r8): ni x nj, C (r11): nj x nl, D (r15): ni x nl
    mov r12, 0
.Li_chk2:
    mov rcx, [rbp-48]
    cmp r12, rcx
    jae .Lend_i2
.Li2:
    mov r13, 0
.Lj_chk2:
    mov rcx, [rbp-72]
    cmp r13, rcx
    jae .Lend_j2
.Lj2:
    mov r14, 0
    xorpd xmm2, xmm2
.Lk_chk2:
    mov rcx, [rbp-56]
    cmp r14, rcx
    jae .Lend_k2
.Lk2:
    # tmp[i*nj + k]
    mov rax, r12
    mov rcx, [rbp-56]
    mul rcx
    add rax, r14
    shl rax, 3
    movsd xmm3, [r8+rax]
    # C[k*nl + j]
    mov rax, r14
    mov rcx, [rbp-72]
    mul rcx
    add rax, r13
    shl rax, 3
    mulsd xmm3, [r11+rax]
    addsd xmm2, xmm3
    inc r14
    jmp .Lk_chk2
.Lend_k2:
    # D[i*nl + j] = alpha * sum + beta * D[i*nl + j]
    mov rax, r12
    mov rcx, [rbp-72]
    mul rcx
    add rax, r13
    shl rax, 3
    movsd xmm4, [r15+rax]
    movsd xmm5, [rbp-80]
    mulsd xmm5, xmm2
    movsd xmm6, [rbp-88]
    mulsd xmm6, xmm4
    addsd xmm5, xmm6
    movsd [r15+rax], xmm5
    inc r13
    jmp .Lj_chk2
.Lend_j2:
    inc r12
    jmp .Li_chk2
.Lend_i2:

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

	.size mm2, .-mm2
