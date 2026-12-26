	.text
	.globl mm2
	.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    sub $48, %rsp

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = tmp
    # %r9  = A
    # %xmm0 = alpha
    # %xmm1 = beta
    # Stack: B, C, D

    mov %rdi, %r12    # r12 = ni
    mov %rsi, %r13    # r13 = nj
    mov %rdx, %r14    # r14 = nk
    mov %rcx, %r15    # r15 = nl
    mov %r8,  %rbx    # rbx = tmp
    mov %r9,  %r10    # r10 = A
    mov -8(%rbp),  %r11   # r11 = B
    mov -16(%rbp), %rcx   # rcx = C
    mov -24(%rbp), %r8    # r8 = D

    # Save alpha and beta
    movsd %xmm0, -32(%rbp)   # alpha
    movsd %xmm1, -40(%rbp)   # beta

    # Phase 1: tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

    xor %rax, %rax           # i = 0
.L_p1_i_loop:
    cmp %r12, %rax
    jge .L_p1_done

    # i = rax
    # pA_row = A + i * nk * 8
    mov %r10, %rdx
    mov %r14, %rcx
    imul %rax, %rcx          # rcx = i * nk
    shl $3, %rcx             # rcx = i * nk * 8
    add %rdx, %rcx           # rcx = pA_row

    # pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx
    mov %r13, %rcx
    imul %rax, %rcx          # rcx = i * nj
    shl $3, %rcx             # rcx = i * nj * 8
    add %rdx, %rcx           # rcx = pTmp_row

    # Zero init tmp[i][0..nj-1]
    mov %rcx, %rsi            # rsi = pTmp_row
    mov %r13, %r10            # r10 = nj
.L_p1_zero:
    test %r10, %r10
    jle .L_p1_k_start
    cmp $4, %r10
    jl .L_p1_zero_scalar
    # 4 or more
    vxorpd %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p1_zero
.L_p1_zero_scalar:
    vxorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p1_zero

.L_p1_k_start:
    # k loop
    xor %r9, %r9              # k = 0
    mov %r14, %r10            # r10 = nk
.L_p1_k_loop:
    cmp %r10, %r9
    jge .L_p1_next_i

    # k = r9
    # Load A[i][k]
    movsd 0(%rcx, %r9, 8), %xmm0

    # scale = A[i][k] * alpha
    movsd -32(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0

    # pB_row = B + k * nj * 8
    mov %r11, %rdx            # r11 = B
    mov %r13, %rcx
    imul %r9, %rcx
    shl $3, %rcx
    add %rdx, %rcx            # rcx = pB_row

    # j loop
    xor %r8, %r8              # r8 = j
    mov %r13, %r10            # r10 = nj
.L_p1_j_loop:
    cmp %r10, %r8
    jge .L_p1_k_next

    # pB_elem = pB_row + j*8
    # pTmp_elem = rsi + j*8 (but rsi was advanced in zero init!)
    # We need the original pTmp_row. Let's save it.
    # Actually, rsi was the start of the tmp row, but it's been modified.
    # Let's recompute pTmp_elem.
    # pTmp_elem = tmp + (i * nj + j) * 8
    mov %rax, %rdx
    imul %r13, %rdx
    add %r8, %rdx
    shl $3, %rdx
    mov %rbx, %rcx
    add %rdx, %rcx            # rcx = pTmp_elem

    # Load B[k][j]
    movsd 0(%r11, %r8, 8), %xmm1

    # tmp[i][j] += scale * B[k][j]
    vmulsd %xmm1, %xmm0, %xmm1
    movsd 0(%rcx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, 0(%rcx)

    inc %r8
    jmp .L_p1_j_loop

.L_p1_k_next:
    inc %r9
    jmp .L_p1_k_loop

.L_p1_next_i:
    inc %rax
    jmp .L_p1_i_loop
.L_p1_done:

    # Phase 2: D = beta * D + (tmp * C)
    # D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

    xor %rax, %rax
.L_p2_i_loop:
    cmp %r12, %rax
    jge .L_p2_done

    # pD_row = D + i * nl * 8
    mov %r8, %rdx             # r8 = D
    mov %r15, %rcx            # rcx = nl
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %rsi            # rsi = pD_row

    # pTmp_row = tmp + i * nj * 8
    mov %rbx, %rdx
    mov %r13, %rcx
    imul %rax, %rcx
    shl $3, %rcx
    add %rdx, %rcx
    mov %rcx, %r11            # r11 = pTmp_row

    # Scale D by beta
    mov %r15, %r10            # r10 = nl
.L_p2_scale:
    test %r10, %r10
    jle .L_p2_j_start
    cmp $4, %r10
    jl .L_p2_scale_scalar
    # Load D vector
    vmovupd 0(%rsi), %ymm0
    # Multiply by beta
    movsd -40(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rsi)
    add $32, %rsi
    sub $4, %r10
    jmp .L_p2_scale
.L_p2_scale_scalar:
    movsd 0(%rsi), %xmm0
    movsd -40(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    add $8, %rsi
    dec %r10
    jmp .L_p2_scale

.L_p2_j_start:
    # j loop
    xor %r9, %r9              # j = 0
    mov %r13, %r10            # r10 = nj
.L_p2_j_loop:
    cmp %r10, %r9
    jge .L_p2_next_i

    # Load tmp[i][j]
    # pTmp_elem = r11 + r9*8
    movsd 0(%r11, %r9, 8), %xmm0

    # pC_row = C + j * nl * 8
    mov %rcx, %rdx            # rcx = C
    mov %r15, %r11
    imul %r9, %r11
    shl $3, %r11
    add %rdx, %r11            # r11 = pC_row

    # l loop
    xor %r8, %r8              # r8 = l
    mov %r15, %r10            # r10 = nl
.L_p2_l_loop:
    cmp %r10, %r8
    jge .L_p2_j_next

    # pC_elem = r11 + r8*8
    # pD_elem = D + (i * nl + l) * 8
    mov %rax, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    shl $3, %rcx
    mov %r8, %rdx
    add %rcx, %rdx            # rdx = pD_elem

    # Load C[j][l]
    movsd 0(%r11, %r8, 8), %xmm1

    # D[i][l] += tmp[i][j] * C[j][l]
    vmulsd %xmm1, %xmm0, %xmm1
    movsd 0(%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, 0(%rdx)

    inc %r8
    jmp .L_p2_l_loop

.L_p2_j_next:
    inc %r9
    jmp .L_p2_j_loop

.L_p2_next_i:
    inc %rax
    jmp .L_p2_i_loop
.L_p2_done:

    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $48, %rsp
    pop %rbp
    ret

	.size mm2, .-mm2
