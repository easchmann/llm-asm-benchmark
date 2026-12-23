    .text
    .code64
    .globl mm2
    .type mm2, @function

mm2:
    push rbx
    push r12
    push r13

    # Load stack arguments into registers
    # After 3 pushes: B at [rsp+24], C at [rsp+32], D at [rsp+40]
    mov rbx, [rsp+24]     # rbx = B
    mov r12, [rsp+32]     # r12 = C
    mov r13, [rsp+40]     # r13 = D
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, rbx=B, r12=C, r13=D

    # ========== Step 1: tmp = A * B ==========
    xor r14, r14
.Li1:
    cmp r14, rdi
    jae .Lend_i1
    xor r15, r15
.Lj1:
    cmp r15, rsi
    jae .Lend_j1
    xor r11, r11
    xorpd xmm2, xmm2
.Lk1:
    cmp r11, rdx
    jae .Lend_k1
    # A[i*nk + k]
    mov rax, r14
    imul rax, rdx
    add rax, r11
    shl rax, 3
    movsd xmm3, [r9+rax]
    # B[k*nj + j]
    mov r10, r11
    imul r10, rsi
    add r10, r15
    shl r10, 3
    mulsd xmm3, [rbx+r10]
    addsd xmm2, xmm3
    inc r11
    jmp .Lk1
.Lend_k1:
    # tmp[i*nj + j] = acc
    mov rax, r14
    imul rax, rsi
    add rax, r15
    shl rax, 3
    movsd [r8+rax], xmm2
    inc r15
    jmp .Lj1
.Lend_j1:
    inc r14
    jmp .Li1
.Lend_i1:

    # ========== Step 2: D = alpha*(tmp*C) + beta*D ==========
    xor r14, r14
.Li2:
    cmp r14, rdi
    jae .Lend_i2
    xor r15, r15
.Lj2:
    cmp r15, rcx
    jae .Lend_j2
    xor r11, r11
    xorpd xmm2, xmm2
.Lk2:
    cmp r11, rsi
    jae .Lend_k2
    # tmp[i*nj + k]
    mov rax, r14
    imul rax, rsi
    add rax, r11
    shl rax, 3
    movsd xmm3, [r8+rax]
    # C[k*nl + j]
    mov r10, r11
    imul r10, rcx
    add r10, r15
    shl r10, 3
    mulsd xmm3, [r12+r10]
    addsd xmm2, xmm3
    inc r11
    jmp .Lk2
.Lend_k2:
    # D[i*nl + j] = alpha * acc + beta * D[i*nl + j]
    mov rax, r14
    imul rax, rcx
    add rax, r15
    shl rax, 3
    movsd xmm5, xmm0
    mulsd xmm5, xmm2
    movsd xmm6, [r13+rax]
    mulsd xmm4, xmm6
    addsd xmm5, xmm4
    movsd [r13+rax], xmm5
    inc r15
    jmp .Lj2
.Lend_j2:
    inc r14
    jmp .Li2
.Lend_i2:

    pop r13
    pop r12
    pop rbx
    ret

    .size mm2, .-mm2
