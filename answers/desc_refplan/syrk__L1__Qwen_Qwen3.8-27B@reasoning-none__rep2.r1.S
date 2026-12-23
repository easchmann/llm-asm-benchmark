    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    # n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx

    # rbx = m & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = pointer to current row of C (starts at C)
    movq    %rdx, %r9
    # r8 = pointer to current row i of A (starts at A)
    movq    %rcx, %r8

    # rdx = i (row index, starts at 0)
    xorq    %rdx, %rdx

.L_outer:
    # Check i < n
    cmpq    %rdi, %rdx
    jge     .L_done

    # r10 = pointer to row j of A (starts at A for each i)
    movq    %rcx, %r10

    # r11 = j (starts at 0)
    xorq    %r11, %r11

.L_j_loop:
    # Check j <= i
    cmpq    %rdx, %r11
    jg      .L_next_i

    # Compute dot product d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r8 points to A[i][0], r10 points to A[j][0]
    # rbx = m & -4 (number of elements in vector part)

    # Vector part: k from 0 to rbx-1, step 4
    vpxor   %ymm2, %ymm2, %ymm2
    movq    %rbx, %rax       # rax = k for vector loop

.L_vec_dot:
    testq   %rax, %rax
    jle     .L_scalar_dot

    # Load 4 doubles from A[i][k..k+3] and A[j][k..k+3]
    vmovupd (%r8, %rax, 8), %ymm3
    vmulpd  (%r10, %rax, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .L_vec_dot

.L_scalar_dot:
    # Reduce ymm2 to scalar: sum 4 lanes
    # ymm2 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [d2, d3]
    vaddpd     %xmm3, %xmm2, %xmm2  # xmm2 = [d0+d2, d1+d3]
    vshufps    $1, %xmm2, %xmm2, %xmm2  # xmm2 = [d1+d3, d0+d2, ...]
    vaddpd     %xmm2, %xmm2, %xmm2      # xmm2 = [d0+d1+d2+d3, ...]

    # Scalar tail: k from rbx to m-1
    movq    %rbx, %rax        # rax = k start for scalar tail

.L_scalar_tail:
    cmpq    %rsi, %rax
    jge     .L_c_update

    # d += A[i][k] * A[j][k]
    vmovsd  (%r8, %rax, 8), %xmm5
    vmulsd  (%r10, %rax, 8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    $1, %rax
    jmp     .L_scalar_tail

.L_c_update:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm2 (lower double)
    # C[i][j] is at r9 + j*8

    leaq    (%r9, %r11, 8), %rax
    vmulsd  (%rax), %xmm1, %xmm2       # xmm2 = beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2       # Wait, that's wrong. Let me redo.

    # Actually:
    # result = beta * C[i][j] + alpha * d
    # We have alpha in xmm0, beta in xmm1, d in xmm2 (lower double)
    # temp = alpha * d
    vmulsd  %xmm0, %xmm2, %xmm5        # xmm5 = alpha * d
    # beta * C[i][j]
    vmulsd  (%rax), %xmm1, %xmm2       # xmm2 = beta * C[i][j]
    vaddsd  %xmm5, %xmm2, %xmm2       # xmm2 = beta*C[i][j] + alpha*d
    vmovsd  %xmm2, (%rax)

    # Advance r10 to next row j+1
    leaq    (%r10, %rsi, 8), %r10
    addq    $1, %r11
    jmp     .L_j_loop

.L_next_i:
    # Advance to next i
    addq    $1, %rdx
    # Advance r9 (C row pointer) by n*8
    leaq    (%r9, %rdi, 8), %r9
    # Advance r8 (A row pointer) by m*8
    leaq    (%r8, %rsi, 8), %r8

    jmp     .L_outer

.L_done:
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
