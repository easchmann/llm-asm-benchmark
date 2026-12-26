.globl gemver
.type gemver, @function

gemver:
    push rbp
    mov rbp, rsp
    sub $128, rsp
    push r12
    push r13
    push r14
    push r15

    # Save arguments (System V ABI)
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: w=[rbp+16], x=[rbp+24], y=[rbp+32], z=[rbp+40]
    mov [rbp-8], rdi              # n
    movsd [rbp-16], xmm0         # alpha
    movsd [rbp-24], xmm1         # beta
    mov [rbp-32], rsi            # A
    mov [rbp-40], rdx            # u1
    mov [rbp-48], rcx            # v1
    mov [rbp-56], r8             # u2
    mov [rbp-64], r9             # v2
    mov [rbp-72], [rbp+16]      # w
    mov [rbp-80], [rbp+24]      # x
    mov [rbp-88], [rbp+32]      # y
    mov [rbp-96], [rbp+40]      # z

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    mov r14, [rbp-8]             # r14 = n
    test r14, r14
    je .step2
    mov r15, [rbp-32]            # r15 = A
    mov r10, [rbp-40]            # r10 = u1
    mov r11, [rbp-48]            # r11 = v1
    mov r12, [rbp-56]            # r12 = u2
    mov r13, [rbp-64]            # r13 = v2
    xor rcx, rcx                  # i = 0

.s1_outer:
    movsd xmm4, [r10+rcx*8]     # u1[i]
    movsd xmm5, [r12+rcx*8]     # u2[i]
    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]        # &A[i*n]
    xor rdx, rdx                 # j = 0

.s1_inner:
    movsd xmm2, [r11+rdx*8]     # v1[j]
    mulsd xmm2, xmm4            # u1[i]*v1[j]
    movsd xmm3, [r13+rdx*8]     # v2[j]
    mulsd xmm3, xmm5            # u2[i]*v2[j]
    addsd xmm2, xmm3            # sum
    addsd xmm2, [rsi+rdx*8]    # += A[i][j]
    movsd [rsi+rdx*8], xmm2     # store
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
    mov r14, [rbp-8]             # r14 = n
    test r14, r14
    je .step3
    mov r15, [rbp-32]            # r15 = A
    mov r10, [rbp-88]            # r10 = y
    mov r11, [rbp-80]            # r11 = x
    mov r12, [rbp-96]            # r12 = z
    movsd xmm1, [rbp-24]        # xmm1 = beta
    xor rcx, rcx                  # i = 0

.s2_outer:
    xorpd xmm0, xmm0            # dot = 0
    xor rdx, rdx                 # j = 0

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
    addsd xmm0, [r12+rcx*8]    # + z[i]
    movsd [r11+rcx*8], xmm0    # store x[i]

    inc rcx
    cmp rcx, r14
    jb .s2_outer

.step3:
    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j(A[i*n + j] * x[j])
    # ============================================================
    mov r14, [rbp-8]             # r14 = n
    test r14, r14
    je .done
    mov r15, [rbp-32]            # r15 = A
    mov r10, [rbp-80]            # r10 = x
    mov r11, [rbp-72]            # r11 = w
    movsd xmm1, [rbp-16]        # xmm1 = alpha
    xor rcx, rcx                  # i = 0

.s3_outer:
    xorpd xmm0, xmm0            # dot = 0
    xor rdx, rdx                 # j = 0
    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]        # &A[i*n]

.s3_inner:
    movsd xmm2, [rsi+rdx*8]    # A[i*n+j]
    movsd xmm3, [r10+rdx*8]    # x[j]
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    inc rdx
    cmp rdx, r14
    jb .s3_inner

    mulsd xmm0, xmm1            # alpha * dot
    addsd xmm0, [r11+rcx*8]    # + w[i]
    movsd [r11+rcx*8], xmm0    # store w[i]

    inc rcx
    cmp rcx, r14
    jb .s3_outer

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    leave
    ret

.size gemver, .-gemver
