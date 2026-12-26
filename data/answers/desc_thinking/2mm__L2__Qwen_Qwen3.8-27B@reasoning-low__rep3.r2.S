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

    # Save pointers
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # r8=tmp, r9=A
    # [rbp+8]=B, [rbp+16]=C, [rbp+24]=D
    # xmm0=alpha, xmm1=beta
    mov %r8, %r12          # r12 = tmp
    mov %r9, %r13          # r13 = A
    mov 8(%rbp), %r14      # r14 = B
    mov 16(%rbp), %r15     # r15 = C
    mov 24(%rbp), %rbx     # rbx = D

    # Save dimensions to local slots
    mov %rdi, -8(%rbp)     # ni
    mov %rsi, -16(%rbp)    # nj
    mov %rdx, -24(%rbp)    # nk
    mov %rcx, -32(%rbp)    # nl

    # Compute strides in bytes
    mov -24(%rbp), %rax    # nk
    shl $3, %rax
    mov %rax, -40(%rbp)    # stride_A_row = nk*8
    mov -16(%rbp), %rax    # nj
    shl $3, %rax
    mov %rax, -48(%rbp)    # stride_B_row = nj*8 (also tmp row stride)
    mov -32(%rbp), %rax    # nl
    shl $3, %rax
    mov %rax, -56(%rbp)    # stride_C_row = nl*8 (also D row stride)

    # Broadcast alpha and beta to YMM
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # ========== STEP 1: tmp = alpha * (A * B) ==========
    mov -8(%rbp), %r8      # r8 = ni
    xor %r9, %r9           # i = 0
.L1_i:
    cmp %r8, %r9
    jge .L1_done

    mov -16(%rbp), %r10    # r10 = nj
    xor %r11, %r11         # r11 = j
.L1_j:
    cmp %r10, %r11
    jge .L1_i_done

    # Check if we can do a vector of 4
    lea 4(%r11), %rax
    cmp %r10, %rax
    jge .L1_j_tail

    # Vector: 4 j values
    vpxor %ymm2, %ymm2, %ymm2

    # A row start: A + i*nk*8
    mov -40(%rbp), %rcx
    imul %r9, %rcx
    lea (%r13, %rcx), %rdx  # rdx = A[i][0]

    # B column j start: B + j*8
    mov %r11, %rcx
    shl $3, %rcx
    lea (%r14, %rcx), %r8   # r8 = B[0][j]

    # k loop (nk iterations)
    mov -24(%rbp), %rcx
.L1_k:
    test %rcx, %rcx
    jle .L1_k_done
    movsd (%rdx), %xmm3
    vmovupd (%r8), %ymm3
    vbroadcastsd %xmm3, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add $8, %rdx
    add -48(%rbp), %r8
    dec %rcx
    jmp .L1_k
.L1_k_done:

    # Store: tmp[i][j..j+3] = alpha * acc
    vmulpd %ymm0, %ymm2, %ymm2
    mov -48(%rbp), %rcx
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

    # Scalar: 1 j value
    vpxor %xmm2, %xmm2, %xmm2

    mov -40(%rbp), %rcx
    imul %r9, %rcx
    lea (%r13, %rcx), %rdx

    mov %r11, %rcx
    shl $3, %rcx
    lea (%r14, %rcx), %r8

    mov -24(%rbp), %rcx
.L1_k_s:
    test %rcx, %rcx
    jle .L1_k_s_done
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add $8, %rdx
    add -48(%rbp), %r8
    dec %rcx
    jmp .L1_k_s
.L1_k_s_done:

    vmulsd %xmm0, %xmm2, %xmm2
    mov -48(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax
    movsd %xmm2, (%rax)

    add $1, %r11
    jmp .L1_j

.L1_i_done:
    inc %r9
    jmp .L1_i
.L1_done:

    # ========== STEP 2: D = tmp * C + beta * D ==========
    mov -8(%rbp), %r8
    xor %r9, %r9
.L2_i:
    cmp %r8, %r9
    jge .L2_done

    mov -32(%rbp), %r10    # r10 = nl
    xor %r11, %r11         # r11 = l
.L2_l:
    cmp %r10, %r11
    jge .L2_i_done

    lea 4(%r11), %rax
    cmp %r10, %rax
    jge .L2_l_tail

    # Vector: 4 l values
    vpxor %ymm2, %ymm2, %ymm2

    # tmp row: tmp + i*nj*8
    mov -48(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rdx

    # C column l: C + l*8
    mov %r11, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %r8

    # j loop (nj iterations)
    mov -16(%rbp), %rcx
.L2_k:
    test %rcx, %rcx
    jle .L2_k_done
    movsd (%rdx), %xmm3
    vmovupd (%r8), %ymm3
    vbroadcastsd %xmm3, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add $8, %rdx
    add -56(%rbp), %r8
    dec %rcx
    jmp .L2_k
.L2_k_done:

    # D[i][l..l+3] = acc + beta * D[i][l..l+3]
    mov -56(%rbp), %rcx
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

    # Scalar: 1 l value
    vpxor %xmm2, %xmm2, %xmm2

    mov -48(%rbp), %rcx
    imul %r9, %rcx
    lea (%r12, %rcx), %rdx

    mov %r11, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %r8

    mov -16(%rbp), %rcx
.L2_k_s:
    test %rcx, %rcx
    jle .L2_k_s_done
    movsd (%rdx), %xmm3
    movsd (%r8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add $8, %rdx
    add -56(%rbp), %r8
    dec %rcx
    jmp .L2_k_s
.L2_k_s_done:

    mov -56(%rbp), %rcx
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
    jmp .L2_l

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
