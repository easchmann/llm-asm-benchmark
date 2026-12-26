.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Save pointers into callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # [rbp+8]=ret, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    # xmm0=alpha, xmm1=beta
    mov %r8, %r12          # r12 = tmp
    mov %r9, %r13          # r13 = A
    mov 16(%rbp), %r14     # r14 = B
    mov 24(%rbp), %r15     # r15 = C
    mov 32(%rbp), %rbx     # rbx = D

    # Save dimensions
    mov %rdi, -32(%rbp)    # ni
    mov %rsi, -40(%rbp)    # nj
    mov %rdx, -48(%rbp)    # nk
    mov %rcx, -56(%rbp)    # nl

    # Compute and store strides (in bytes)
    mov %rdx, %rax
    shl $3, %rax
    mov %rax, -8(%rbp)     # nk*8
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, -16(%rbp)    # nj*8
    mov %rcx, %rax
    shl $3, %rax
    mov %rax, -24(%rbp)    # nl*8

    # Broadcast alpha and beta to YMM
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # ========== STEP 1: tmp = alpha * (A * B) ==========
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    mov -32(%rbp), %r8     # r8 = ni
    xor %r9, %r9           # r9 = i
.L1_i:
    cmp %r8, %r9
    jge .L1_done

    mov -40(%rbp), %r10    # r10 = nj
    xor %r11, %r11         # r11 = j
.L1_j:
    lea 4(%r11), %rax
    cmp %r10, %rax
    jge .L1_j_tail

    # --- Vector: 4 j values ---
    vpxor %ymm2, %ymm2, %ymm2

    # A row pointers
    mov -8(%rbp), %rcx     # nk*8
    imul %r9, %rcx         # i * nk * 8
    lea (%r13, %rcx), %rdx  # rdx = A row start
    lea (%rdx, %rcx), %rax  # rax = A row end

    # B column j pointer
    mov %r11, %rcx
    shl $3, %rcx
    lea (%r14, %rcx), %r8  # r8 = B + j*8

    .L1_k:
        movsd (%rdx), %xmm3
        vmovupd (%r8), %ymm3
        vbroadcastsd %xmm3, %ymm4
        vmulpd %ymm3, %ymm4, %ymm4
        vaddpd %ymm4, %ymm2, %ymm2
        add $8, %rdx
        add -16(%rbp), %r8
        cmp %rax, %rdx
        jl .L1_k

    # Store: tmp[i][j..j+3] = alpha * acc
    vmulpd %ymm0, %ymm2, %ymm2
    mov -16(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax
    vmovupd %ymm2, (%rax)

    add $4, %r11
    jmp .L1_j

.L1_j_tail:
    cmp %r10, %r11
    jge .L1_i_done

    # --- Scalar: 1 j value ---
    vpxor %xmm2, %xmm2, %xmm2

    mov -8(%rbp), %rcx
    imul %r9, %rcx
    lea (%r13, %rcx), %rdx

    mov %r11, %rcx
    shl $3, %rcx
    lea (%r14, %rcx), %r8

    mov -48(%rbp), %rcx
.L1_k_s:
    test %rcx, %rcx
    jle .L1_k_s_done
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add $8, %rdx
    add -16(%rbp), %r8
    dec %rcx
    jmp .L1_k_s
.L1_k_s_done:

    vmulsd %xmm0, %xmm2, %xmm2
    mov -16(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax
    movsd %xmm2, (%rax)

    add $1, %r11
    jmp .L1_j_tail

.L1_i_done:
    inc %r9
    jmp .L1_i
.L1_done:

    # ========== STEP 2: D = tmp * C + beta * D ==========
    # D[i][l] = sum_{j=0}^{nj-1} tmp[i][j] * C[j][l] + beta * D[i][l]
    mov -32(%rbp), %r8     # r8 = ni
    xor %r9, %r9           # r9 = i
.L2_i:
    cmp %r8, %r9
    jge .L2_done

    mov -56(%rbp), %r10    # r10 = nl
    xor %r11, %r11         # r11 = l
.L2_l:
    lea 4(%r11), %rax
    cmp %r10, %rax
    jge .L2_l_tail

    # --- Vector: 4 l values ---
    vpxor %ymm2, %ymm2, %ymm2

    # tmp row pointer
    mov -16(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rdx  # rdx = tmp row start

    # C column l pointer
    mov %r11, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %r8  # r8 = C + l*8

    # tmp row end
    mov -16(%rbp), %rax
    add %rdx, %rax         # rax = tmp row end

    .L2_k:
        movsd (%rdx), %xmm3
        vmovupd (%r8), %ymm3
        vbroadcastsd %xmm3, %ymm4
        vmulpd %ymm3, %ymm4, %ymm4
        vaddpd %ymm4, %ymm2, %ymm2
        add $8, %rdx
        add -24(%rbp), %r8
        cmp %rax, %rdx
        jl .L2_k

    # D[i][l..l+3] = acc + beta * D[i][l..l+3]
    mov -24(%rbp), %rcx
    imul %r9, %rcx
    lea (%rbx, %rcx), %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax
    vmovupd (%rax), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    add $4, %r11
    jmp .L2_l

.L2_l_tail:
    cmp %r10, %r11
    jge .L2_i_done

    # --- Scalar: 1 l value ---
    vpxor %xmm2, %xmm2, %xmm2

    mov -16(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rdx

    mov %r11, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %r8

    mov -40(%rbp), %rcx
.L2_k_s:
    test %rcx, %rcx
    jle .L2_k_s_done
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add $8, %rdx
    add -24(%rbp), %r8
    dec %rcx
    jmp .L2_k_s
.L2_k_s_done:

    mov -24(%rbp), %rcx
    imul %r9, %rcx
    lea (%rbx, %rcx), %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax
    movsd (%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    movsd %xmm3, (%rax)

    add $1, %r11
    jmp .L2_l_tail

.L2_i_done:
    inc %r9
    jmp .L2_i
.L2_done:

    # Epilogue
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
