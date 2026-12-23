    .globl gemver
    .type gemver, @function

gemver:
    push rbp
    mov rbp, rsp
    sub rsp, 128

    # Save arguments to stack
    mov [rbp-8], rdi            # n
    movsd [rbp-16], xmm0       # alpha
    movsd [rbp-24], xmm1       # beta
    mov [rbp-32], rsi          # A
    mov [rbp-40], rdx          # u1
    mov [rbp-48], rcx          # v1
    mov [rbp-56], r8           # u2
    mov [rbp-64], r9           # v2
    mov [rbp-72], [rbp+16]     # w
    mov [rbp-80], [rbp+24]     # x
    mov [rbp-88], [rbp+32]     # y
    mov [rbp-96], [rbp+40]     # z

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .step2_start

    mov r15, [rbp-32]          # A
    mov r10, [rbp-48]          # v1
    mov r11, [rbp-64]          # v2
    mov rcx, 0                  # i = 0

.s1_outer:
    movsd xmm4, [rbp-40+rcx*8]   # u1[i]
    movsd xmm5, [rbp-56+rcx*8]   # u2[i]
    vpbroadcastq ymm0, xmm4      # broadcast u1[i] to 4 lanes
    vpbroadcastq ymm1, xmm5      # broadcast u2[i] to 4 lanes

    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]        # &A[i*n]

    mov rdx, 0                   # j = 0
    mov r8, r14
    and r8, -4                   # n & ~3 (vector portion length)

.s1_inner_vec:
    cmp rdx, r8
    jge .s1_tail
    vmovupd ymm2, [r10+rdx*8]   # v1[j..j+3]
    vmovupd ymm3, [r11+rdx*8]   # v2[j..j+3]
    vmulpd ymm2, ymm2, ymm0     # u1[i] * v1[j..j+3]
    vmulpd ymm3, ymm3, ymm1     # u2[i] * v2[j..j+3]
    vaddpd ymm2, ymm2, ymm3     # sum
    vaddpd ymm2, ymm2, [rsi+rdx*8]  # A[row][j..j+3] += sum
    vmovupd [rsi+rdx*8], ymm2
    add rdx, 4
    jmp .s1_inner_vec

.s1_tail:
    mov r8, r14
    and r8, 3
    test r8, r8
    jz .s1_next_i
.s1_tail_loop:
    movsd xmm2, [r10+rdx*8]
    movsd xmm3, [r11+rdx*8]
    mulsd xmm2, xmm4
    mulsd xmm3, xmm5
    addsd xmm2, xmm3
    addsd [rsi+rdx*8], xmm2
    inc rdx
    dec r8
    jnz .s1_tail_loop

.s1_next_i:
    inc rcx
    cmp rcx, r14
    jb .s1_outer

    vzeroupper

.step2_start:
    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[i] += beta * sum_j(A[j*n + i] * y[j]) + z[i]
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .step3_start

    mov r15, [rbp-32]          # A
    mov r10, [rbp-88]          # y
    mov r11, [rbp-80]          # x
    mov r8, [rbp-96]           # z
    movsd xmm1, [rbp-24]       # beta
    mov rcx, 0                  # i = 0

.s2_outer:
    xorpd xmm0, xmm0            # dot = 0
    mov rdx, 0                  # j = 0

.s2_inner:
    mov rax, r14
    imul rax, rdx               # j * n
    add rax, rcx                # j*n + i
    shl rax, 3                  # (j*n + i) * 8
    movsd xmm2, [r15+rax]      # A[j*n+i]
    movsd xmm3, [r10+rdx*8]    # y[j]
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    inc rdx
    cmp rdx, r14
    jb .s2_inner

    # x[i] += beta * dot + z[i]
    mulsd xmm0, xmm1
    addsd xmm0, [r11+rcx*8]
    addsd xmm0, [r8+rcx*8]
    movsd [r11+rcx*8], xmm0

    inc rcx
    cmp rcx, r14
    jb .s2_outer

.step3_start:
    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j(A[i*n + j] * x[j])
    # ============================================================
    mov r14, [rbp-8]
    test r14, r14
    je .done

    mov r15, [rbp-32]          # A
    mov r10, [rbp-80]          # x
    mov r11, [rbp-72]          # w
    movsd xmm1, [rbp-16]       # alpha
    mov rcx, 0                  # i = 0

.s3_outer:
    xorpd xmm0, xmm0            # dot = 0
    mov rdx, 0                  # j = 0
    mov rax, r14
    imul rax, rcx
    lea rsi, [r15+rax*8]       # &A[i*n]

.s3_inner:
    movsd xmm2, [rsi+rdx*8]   # A[i*n+j]
    movsd xmm3, [r10+rdx*8]   # x[j]
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    inc rdx
    cmp rdx, r14
    jb .s3_inner

    # w[i] += alpha * dot
    mulsd xmm0, xmm1
    addsd xmm0, [r11+rcx*8]
    movsd [r11+rcx*8], xmm0

    inc rcx
    cmp rcx, r14
    jb .s3_outer

.done:
    leave
    ret

    .size gemver, .-gemver
