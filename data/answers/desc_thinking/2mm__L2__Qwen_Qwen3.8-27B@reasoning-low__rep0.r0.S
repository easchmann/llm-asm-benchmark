.globl mm2
.type mm2, @function
.text

mm2:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    sub rsp, 64

    movapd xmm2, xmm0
    movapd xmm3, xmm1

    mov r12, [rsp+120]
    mov r13, [rsp+128]
    mov r14, [rsp+136]
    mov r15, [rsp+144]
    mov rbx, [rsp+152]

    mov r8, rdi
    mov r9, rsi
    mov r10, rdx
    mov r11, rcx

    ; ===== Step 1: tmp = alpha * (A * B) =====
    ; tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xor rax, rax
.L1_i:
    cmp rax, r8
    jge .L1_done
    mov rcx, rax
    imul rcx, r10
    lea rcx, [r13 + rcx*8]
    mov [rsp+0], rcx
    mov rcx, rax
    imul rcx, r9
    lea rcx, [r12 + rcx*8]
    mov [rsp+8], rcx
    xor rsi, rsi
.L1_j:
    cmp rsi, r9
    jge .L1_next_i
    xorpd xmm0, xmm0
    mov rcx, [rsp+0]
    lea rdx, [r14 + rsi*8]
    mov rbp, r9
    shl rbp, 3
    xor rdi, rdi
.L1_k:
    cmp rdi, r10
    jge .L1_store
    movsd xmm1, [rcx]
    mulsd xmm1, [rdx]
    addsd xmm0, xmm1
    inc rdi
    add rcx, $8
    add rdx, rbp
    jmp .L1_k
.L1_store:
    mov rcx, [rsp+8]
    lea rcx, [rcx + rsi*8]
    mulsd xmm0, xmm2
    movsd [rcx], xmm0
    inc rsi
    jmp .L1_j
.L1_next_i:
    inc rax
    jmp .L1_i
.L1_done:

    ; ===== Step 2: D = tmp * C + beta * D =====
    ; D[i*nl+j] = sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j] + beta * D[i*nl+j]
    xor rax, rax
.L2_i:
    cmp rax, r8
    jge .L2_done
    mov rcx, rax
    imul rcx, r9
    lea rcx, [r12 + rcx*8]
    mov [rsp+16], rcx
    mov rcx, rax
    imul rcx, r11
    lea rcx, [rbx + rcx*8]
    mov [rsp+24], rcx
    xor rsi, rsi
.L2_j:
    cmp rsi, r11
    jge .L2_next_i
    xorpd xmm0, xmm0
    mov rcx, [rsp+16]
    lea rdx, [r15 + rsi*8]
    mov rbp, r11
    shl rbp, 3
    xor rdi, rdi
.L2_k:
    cmp rdi, r9
    jge .L2_store
    movsd xmm1, [rcx]
    mulsd xmm1, [rdx]
    addsd xmm0, xmm1
    inc rdi
    add rcx, $8
    add rdx, rbp
    jmp .L2_k
.L2_store:
    mov rcx, [rsp+24]
    lea rcx, [rcx + rsi*8]
    movsd xmm1, [rcx]
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [rcx], xmm0
    inc rsi
    jmp .L2_j
.L2_next_i:
    inc rax
    jmp .L2_i
.L2_done:

    add rsp, 64
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

.size mm2, .-mm2
