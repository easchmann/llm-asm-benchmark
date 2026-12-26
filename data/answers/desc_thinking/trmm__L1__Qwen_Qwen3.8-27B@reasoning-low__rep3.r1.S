    .globl trmm
    .type trmm, @function
    .size trmm, . - trmm

trmm:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    push %rax
    sub $16, %rsp

    mov %rdi, %r12        # r12 = m
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    movsd %xmm0, (%rsp)   # store alpha on stack

    xor %eax, %eax        # i = 0

.L_i_loop:
    # rax = i, r12 = m, r13 = n, r14 = A, r15 = B, (%rsp) = alpha
    mov %r13, %r9         # r9 = n (columns remaining)
    xor %r8, %r8          # r8 = col offset

.L_col_loop:
    cmp $8, %r9
    jb .L_tail_start

    # Compute &B[i][col]
    mov %rax, %rbx
    imul %r13, %rbx       # rbx = i * n
    add %r8, %rbx         # rbx = i*n + col
    add %r15, %rbx        # rbx = &B[i][col]

    # Load B[i][col..col+7] into accumulators
    vmovupd (%rbx), %ymm0
    vmovupd 8(%rbx), %ymm1
    vmovupd 16(%rbx), %ymm2
    vmovupd 24(%rbx), %ymm3
    vmovupd 32(%rbx), %ymm4
    vmovupd 40(%rbx), %ymm5
    vmovupd 48(%rbx), %ymm6
    vmovupd 56(%rbx), %ymm7

    lea (%rax, 1), %r10   # r10 = k = i + 1

.L_k_loop:
    cmp %r12, %r10
    jae .L_after_k

    # Compute &A[k][i] = A + k*m + i
    mov %r10, %r11
    imul %r12, %r11
    add %rax, %r11
    add %r14, %r11

    # Broadcast A[k][i] to ymm8
    vmovddup (%r11), %ymm8

    # Compute &B[k][col] = B + k*n + col
    mov %r10, %r11
    imul %r13, %r11
    add %r8, %r11
    add %r15, %r11

    # acc[j] += A[k][i] * B[k][col+j] for j=0..7
    vmulpd (%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmulpd 8(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm1, %ymm1
    vmulpd 16(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm2, %ymm2
    vmulpd 24(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm3, %ymm3
    vmulpd 32(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm4, %ymm4
    vmulpd 40(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm5, %ymm5
    vmulpd 48(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm6, %ymm6
    vmulpd 56(%r11), %ymm8, %ymm9
    vaddpd %ymm9, %ymm7, %ymm7

    inc %r10
    jmp .L_k_loop

.L_after_k:
    # Multiply by alpha
    vmovddup (%rsp), %ymm9

    vmulpd %ymm9, %ymm0, %ymm0
    vmulpd %ymm9, %ymm1, %ymm1
    vmulpd %ymm9, %ymm2, %ymm2
    vmulpd %ymm9, %ymm3, %ymm3
    vmulpd %ymm9, %ymm4, %ymm4
    vmulpd %ymm9, %ymm5, %ymm5
    vmulpd %ymm9, %ymm6, %ymm6
    vmulpd %ymm9, %ymm7, %ymm7

    # Store B[i][col..col+7]
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm1, 8(%rbx)
    vmovupd %ymm2, 16(%rbx)
    vmovupd %ymm3, 24(%rbx)
    vmovupd %ymm4, 32(%rbx)
    vmovupd %ymm5, 40(%rbx)
    vmovupd %ymm6, 48(%rbx)
    vmovupd %ymm7, 56(%rbx)

    add $8, %r8
    sub $8, %r9
    jmp .L_col_loop

.L_tail_start:
    # r8 = col offset, r9 = remaining columns (0..7)

.L_tail_loop:
    test %r9, %r9
    je .L_tail_done

    # &B[i][r8]
    mov %rax, %rbx
    imul %r13, %rbx
    add %r8, %rbx
    add %r15, %rbx

    # acc = B[i][r8]
    movsd (%rbx), %xmm1

    lea (%rax, 1), %r10   # k = i + 1

.L_tail_k_loop:
    cmp %r12, %r10
    jae .L_tail_after_k

    # a = A[k*m + i]
    mov %r10, %r11
    imul %r12, %r11
    add %rax, %r11
    add %r14, %r11
    movsd (%r11), %xmm2

    # b = B[k*n + r8]
    mov %r10, %r11
    imul %r13, %r11
    add %r8, %r11
    add %r15, %r11
    movsd (%r11), %xmm3

    # acc += a * b
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    inc %r10
    jmp .L_tail_k_loop

.L_tail_after_k:
    # B[i][r8] = alpha * acc
    movsd (%rsp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rbx)

    dec %r9
    inc %r8
    jmp .L_tail_loop

.L_tail_done:
    inc %rax
    cmp %r12, %rax
    jl .L_i_loop

    vzeroupper
    add $16, %rsp
    pop %rax
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
