.globl gemver
.type gemver, @function

gemver:
    push rbp
    mov rbp, rsp
    sub $128, rsp

    # Save arguments to local variables
    mov rdi, [rbp-8]              # n
    movsd xmm0, [rbp-16]         # alpha
    movsd xmm1, [rbp-24]         # beta
    mov rsi, [rbp-32]            # A
    mov rdx, [rbp-40]            # u1
    mov rcx, [rbp-48]            # v1
    mov r8, [rbp-56]             # u2
    mov r9, [rbp-64]             # v2
    # w at [rbp+16], x at [rbp+24], y at [rbp+32], z at [rbp+40]

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .step2
    mov r15, [rbp-32]            # A
    mov r10, [rbp-40]            # u1
    mov r11, [rbp-48]            # v1
    mov r12, [rbp-56]            # u2
    mov r13, [rbp-64]            # v2
    mov rcx, $0                   # i = 0

.s1_outer:
    movsd xmm4, [r10+rcx*8]      # u1[i]
    movsd xmm5, [r12+rcx*8]      # u2[i]
    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]         # &A[i*n]
    mov rdx, $0                   # j = 0

.s1_inner:
    movsd xmm2, [r11+rdx*8]      # v1[j]
    mulsd xmm2, xmm4             # u1[i]*v1[j]
    movsd xmm3, [r13+rdx*8]      # v2[j]
    mulsd xmm3, xmm5             # u2[i]*v2[j]
    addsd xmm2, xmm3             # sum
    addsd xmm2, [rsi+rdx*8]     # += A[i][j]
    movsd xmm2, [rsi+rdx*8]      # store
    inc rdx
    cmp rdx, r14
    jb .s1_inner

    inc rcx
    cmp rcx, r14
    jb .s1_outer

.step2:
    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[i] += beta * sum_j(A[j*n + i] * y[j]) + z[i]
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .step3
    mov r15, [rbp-32]            # A
    mov r10, [rbp+32]            # y
    mov r11, [rbp+24]            # x
    mov r8, [rbp+40]             # z
    movsd xmm1, [rbp-24]         # beta
    mov rcx, $0                   # i = 0

.s2_outer:
    xorpd xmm0, xmm0            # dot = 0
    mov rdx, $0                   # j = 0

.s2_inner:
    mov rax, r14
    imul rax, rdx               # j * n
    add rax, rcx                # j*n + i
    shl rax, $3                 # * 8
    movsd xmm2, [r15+rax]      # A[j*n+i]
    movsd xmm3, [r10+rdx*8]    # y[j]
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    inc rdx
    cmp rdx, r14
    jb .s2_inner

    mulsd xmm0, xmm1            # beta * dot
    addsd xmm0, [r11+rcx*8]    # + x[i]
    addsd xmm0, [r8+rcx*8]     # + z[i]
    movsd xmm0, [r11+rcx*8]    # store x[i]

    inc rcx
    cmp rcx, r14
    jb .s2_outer

.step3:
    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j(A[i*n + j] * x[j])
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .done
    mov r15, [rbp-32]            # A
    mov r10, [rbp+24]            # x
    mov r11, [rbp+16]            # w
    movsd xmm1, [rbp-16]         # alpha
    mov rcx, $0                   # i = 0

.s3_outer:
    xorpd xmm0, xmm0            # dot = 0
    mov rdx, $0                   # j = 0
    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]        # &A[i*n]

.s3_inner:
    movsd xmm2, [rsi+rdx*8]   # A[i*n+j]
    movsd xmm3, [r10+rdx*8]   # x[j]
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    inc rdx
    cmp rdx, r14
    jb .s3_inner

    mulsd xmm0, xmm1            # alpha * dot
    addsd xmm0, [r11+rcx*8]    # + w[i]
    movsd xmm0, [r11+rcx*8]    # store w[i]

    inc rcx
    cmp rcx, r14
    jb .s3_outer

.done:
    leave
    ret

.size gemver, .-gemver
