    .text
    .code64
    .globl mm2
    .type mm2, @function

mm2:
    push %rbp
    push %r15
    push %r14
    push %r13
    push %r12
    push %rbx
    push %r10
    push %r11
    sub $32, %rsp

    # Parameters (System V AMD64 ABI):
    # %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=tmp, %r9=A
    # [rsp+104]=B, [rsp+112]=C, [rsp+120]=D
    # %xmm0=alpha, %xmm1=beta

    mov %rdi, %r12              # r12 = ni
    mov %rsi, %r13              # r13 = nj
    mov %rdx, %r14              # r14 = nk
    mov %rcx, %rbx              # rbx = nl
    mov %r8, %r10               # r10 = tmp
    mov %r9, %r11               # r11 = A
    mov 104(%rsp), %r15         # r15 = B
    mov 112(%rsp), %r9          # r9 = C
    mov 120(%rsp), %r8          # r8 = D

    # Precompute strides
    mov %r13, %rax
    shl $3, %rax
    mov %rax, 8(%rsp)           # 8(%rsp) = nj*8 (B row stride)

    mov %rbx, %rax
    shl $3, %rax
    mov %rax, 0(%rsp)           # 0(%rsp) = nl*8 (C row stride)

    # ========== PHASE 1: tmp = alpha * (A * B) ==========
    xor %ecx, %ecx              # i = 0
.p1_i:
    cmp %r12, %rcx              # i < ni?
    jge .p1_done

    # A_row_base = &A[i][0] = A + i*nk*8
    mov %rcx, %rax
    imul %r14, %rax
    shl $3, %rax
    add %r11, %rax
    mov %rax, 16(%rsp)          # save A_row_base

    # tmp_row_base = &tmp[i][0] = tmp + i*nj*8
    mov %rcx, %rax
    imul %r13, %rax
    shl $3, %rax
    add %r10, %rax
    mov %rax, 24(%rsp)          # save tmp_row_base

    xor %edi, %edi              # j = 0
.p1_j:
    cmp %r13, %rdi              # j < nj?
    jge .p1_i_next

    # B_col_j = &B[0][j] = B + j*8
    mov %r15, %rsi
    mov %rdi, %rax
    shl $3, %rax
    add %rax, %rsi

    # A pointer
    mov 16(%rsp), %rax

    # Dot product: sum = 0; for k: sum += A[i][k] * B[k][j]
    xorpd %xmm2, %xmm2
    xor %ebp, %ebp              # k = 0
.p1_k:
    cmp %r14, %rbp              # k < nk?
    jge .p1_k_done

    movsd (%rax), %xmm3         # xmm3 = A[i][k]
    mulsd (%rsi), %xmm3         # xmm3 *= B[k][j]
    addsd %xmm3, %xmm2          # sum += xmm3

    add $8, %rax                # A_ptr += 8
    add 8(%rsp), %rsi           # B_ptr += nj*8
    inc %rbp
    jmp .p1_k
.p1_k_done:

    # tmp[i][j] = alpha * sum
    mov 24(%rsp), %rax
    mov %rdi, %rdx
    shl $3, %rdx
    add %rdx, %rax              # rax = &tmp[i][j]
    mulsd %xmm0, %xmm2          # xmm2 = alpha * sum
    movsd %xmm2, (%rax)

    inc %rdi                   # j++
    jmp .p1_j
.p1_i_next:
    inc %rcx                   # i++
    jmp .p1_i
.p1_done:

    # ========== PHASE 2: D = beta * D + tmp * C ==========
    xor %ecx, %ecx              # i = 0
.p2_i:
    cmp %r12, %rcx              # i < ni?
    jge .p2_done

    # tmp_row = &tmp[i][0] = tmp + i*nj*8
    mov %rcx, %rax
    imul %r13, %rax
    shl $3, %rax
    add %r10, %rax
    mov %rax, 16(%rsp)

    # D_row = &D[i][0] = D + i*nl*8
    mov %rcx, %rax
    imul %rbx, %rax
    shl $3, %rax
    add %r8, %rax
    mov %rax, 24(%rsp)

    xor %edi, %edi              # j = 0
.p2_j:
    cmp %rbx, %rdi              # j < nl?
    jge .p2_i_next

    # C_col_j = &C[0][j] = C + j*8
    mov %r9, %rsi
    mov %rdi, %rax
    shl $3, %rax
    add %rax, %rsi

    # D[i][j] address
    mov 24(%rsp), %rdx
    mov %rdi, %rax
    shl $3, %rax
    add %rax, %rdx

    # Dot product: sum = 0; for k: sum += tmp[i][k] * C[k][j]
    xorpd %xmm2, %xmm2
    mov 16(%rsp), %rax
    xor %ebp, %ebp              # k = 0
.p2_k:
    cmp %r13, %rbp              # k < nj?
    jge .p2_k_done

    movsd (%rax), %xmm3
    mulsd (%rsi), %xmm3
    addsd %xmm3, %xmm2

    add $8, %rax
    add 0(%rsp), %rsi
    inc %rbp
    jmp .p2_k
.p2_k_done:

    # D[i][j] = beta * D[i][j] + sum
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdx)

    inc %rdi
    jmp .p2_j
.p2_i_next:
    inc %rcx
    jmp .p2_i
.p2_done:

    # Epilogue
    add $32, %rsp
    pop %r11
    pop %r10
    pop %rbx
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    pop %rbp
    ret

    .size mm2, .-mm2
