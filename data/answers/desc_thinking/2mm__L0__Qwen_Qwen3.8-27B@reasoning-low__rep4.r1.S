    .code64
    .globl mm2
    .text
    .p2align 4
mm2:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Argument mapping (System V x86-64):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    mov r10, r8              # r10 = tmp
    mov r11, r9              # r11 = A
    mov r12, [rsp+56]       # r12 = B
    mov r13, [rsp+64]       # r13 = C
    mov r14, [rsp+72]       # r14 = D

    movsd xmm2, xmm0        # xmm2 = alpha
    movsd xmm3, xmm1        # xmm3 = beta

    # Precompute nj*8 (stride for B rows)
    mov rbp, rsi
    sal rbp, 3              # rbp = nj * 8

    # ========== Phase 1: tmp = alpha * A * B ==========
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xor r15, r15            # i = 0
.p1_i:
    cmp r15, rdi
    jge .p1_done

    xor rax, rax            # j = 0
.p1_j:
    cmp rax, rsi
    jge .p1_next_i

    xorps xmm0, xmm0        # sum = 0.0
    xor rbx, rbx            # k = 0

    # A pointer: &A[i*nk]
    mov r9, r15
    imul r9, rdx
    sal r9, 3
    lea r9, [r11 + r9]

    # B pointer: &B[0*nj + j] = &B[j]
    lea r8, [r12 + rax*8]

.p1_k:
    cmp rbx, rdx
    jge .p1_k_done
    movsd xmm4, [r9]
    movsd xmm5, [r8]
    mulsd xmm4, xmm5
    addsd xmm0, xmm4
    add r9, 8               # next element in A row
    add r8, rbp             # next row in B (stride nj*8)
    inc rbx
    jmp .p1_k
.p1_k_done:

    # Store: tmp[i*nj + j] = alpha * sum
    mov r9, r15
    imul r9, rsi
    sal r9, 3
    lea r9, [r10 + r9 + rax*8]
    mulsd xmm0, xmm2
    movsd [r9], xmm0

    inc rax
    jmp .p1_j
.p1_next_i:
    inc r15
    jmp .p1_i
.p1_done:

    # ========== Phase 2: D = beta*D + tmp * C ==========
    # D[i][j] = beta*D[i][j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]

    # Reuse r12 for nl*8 (B pointer no longer needed)
    mov r12, rcx
    sal r12, 3              # r12 = nl * 8

    xor r15, r15            # i = 0
.p2_i:
    cmp r15, rdi
    jge .p2_done

    xor rax, rax            # j = 0
.p2_j:
    cmp rax, rcx
    jge .p2_next_i

    xorps xmm0, xmm0        # sum = 0.0
    xor rbx, rbx            # k = 0

    # tmp pointer: &tmp[i*nj]
    mov r9, r15
    imul r9, rsi
    sal r9, 3
    lea r9, [r10 + r9]

    # C pointer: &C[0*nl + j] = &C[j]
    lea r8, [r13 + rax*8]

.p2_k:
    cmp rbx, rsi
    jge .p2_k_done
    movsd xmm4, [r9]
    movsd xmm5, [r8]
    mulsd xmm4, xmm5
    addsd xmm0, xmm4
    add r9, 8               # next element in tmp row
    add r8, r12             # next row in C (stride nl*8)
    inc rbx
    jmp .p2_k
.p2_k_done:

    # D[i*nl + j] = beta * D[i*nl + j] + sum
    mov r9, r15
    imul r9, rcx
    sal r9, 3
    lea r9, [r14 + r9 + rax*8]
    movsd xmm1, [r9]
    mulsd xmm1, xmm3        # beta * D[i][j]
    addsd xmm0, xmm1        # sum + beta*D[i][j]
    movsd [r9], xmm0

    inc rax
    jmp .p2_j
.p2_next_i:
    inc r15
    jmp .p2_i
.p2_done:

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
