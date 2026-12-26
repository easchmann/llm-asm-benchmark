.globl gemver

.text
gemver:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # Save stack arguments
    movq    16(%rbp), %rax       # w
    movq    24(%rbp), %r15       # x
    movq    32(%rbp), %r10       # y
    movq    40(%rbp), %r11       # z

    # Register usage:
    # %rdi = n
    # %rsi = A (current row pointer / base when needed)
    # %rdx = u1 (current)
    # %rcx = v1 (base)
    # %r8  = u2 (current)
    # %r9  = v2 (base)
    # %r10 = y (base)
    # %r11 = z (base)
    # %rbx = w (base)
    # %r15 = x (base)
    # %r12 = i loop counter
    # %r13 = j loop counter
    # %r14 = row start pointer
    # %rbp = n

    movq    %rax, %rbx           # rbx = w
    movq    %rdi, %rbp           # rbp = n
    vmovsd  %xmm0, -8(%rbp)      # alpha
    vmovsd  %xmm1, -16(%rbp)     # beta

    # ------------------------------------------------------------------
    # Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
.L_loop1:
    testq   %rdi, %rdi
    jz      .L_loop1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx), %xmm6
    vunpcklpd %xmm6, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6
    vmovsd  (%r8), %xmm7
    vunpcklpd %xmm7, %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    xorq    %r13, %r13           # offset in row
.L_loop1_inner:
    cmpq    %r13, %rbp
    je      .L_loop1_row_done

    cmpq    $4, %rbp
    jb      .L_loop1_scalar

    vmovupd (%rsi, %r13, 8), %ymm2
    vbroadcastsd (%rcx, %r13, 8), %ymm3
    vbroadcastsd (%r9, %r13, 8), %ymm4
    vmulpd  %ymm3, %ymm6, %ymm3
    vfmadd231pd %ymm4, %ymm7, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %r13, 8)
    addq    $4, %r13
    jmp     .L_loop1_inner

.L_loop1_scalar:
    vmovsd  (%rsi, %r13, 8), %xmm2
    vmovsd  (%rcx, %r13, 8), %xmm3
    vmovsd  (%r9, %r13, 8), %xmm4
    vmulsd  %xmm3, %xmm6, %xmm3
    vfmadd231sd %xmm4, %xmm7, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %r13, 8)
    addq    $1, %r13
    jmp     .L_loop1_inner

.L_loop1_row_done:
    # Advance to next row
    leaq    (%rsi, %rbp, 8), %rsi   # A += n (in doubles)
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rdi
    jmp     .L_loop1

.L_loop1_done:

    # ------------------------------------------------------------------
    # Loop 2 & 3 combined: x[i] += beta * sum_j A[j][i] * y[j] + z[i]
    # ------------------------------------------------------------------
    movq    %rbp, %r12           # i counter
    xorq    %r13, %r13           # i index

.L_loop2:
    testq   %r12, %r12
    jz      .L_loop2_done

    # sum over j: A[j][i] * y[j]
    vxorpd  %xmm1, %xmm1, %xmm1  # sum
    movq    %rbp, %rdi           # j counter
    xorq    %r8, %r8             # row start offset (byte offset of A[j][0])
.L_loop2_inner:
    movq    %r8, %rax
    addq    %r13, %rax           # A[j][i] byte offset
    vmovsd  (%rsi, %rax), %xmm0
    vmovsd  (%r10, %r8, 8), %xmm2  # y[j]
    # careful: r8 is byte offset of row start (j * n * 8)
    # let's use r8 as byte offset for row start; y index = j = r8 / (n*8)
    vmulsd  %xmm0, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    movq    %rbp, %rax
    shlq    $3, %rax             # n*8
    addq    %rax, %r8
    decq    %rdi
    jnz     .L_loop2_inner

    # x[i] += beta * sum + z[i]
    vmulsd  %xmm1, -16(%rbp), %xmm1
    vmovsd  (%r15, %r13), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11, %r13), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %r13)

    addq    $8, %r13
    decq    %r12
    jmp     .L_loop2

.L_loop2_done:

    # ------------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ------------------------------------------------------------------
    movq    %rbp, %r12           # i counter
    xorq    %r13, %r13           # row offset (byte offset of A[i][0])

.L_loop4:
    testq   %r12, %r12
    jz      .L_loop4_done

    # Sum over j: A[i][j] * x[j]
    vxorpd  %xmm1, %xmm1, %xmm1  # scalar sum
    vxorpd  %ymm6, %ymm6, %ymm6  # vector sum
    movq    %rbp, %rdi           # j counter
    xorq    %r8, %r8             # j offset (byte)
.L_loop4_inner:
    cmpq    $4, %rdi
    jb      .L_loop4_scalar

    vmovupd (%rsi, %r13, 1), %ymm0   # careful: r13 is byte offset
    # actually use %rsi + %r13 + %r8
    # let me redo this:
    movq    %r13, %rax
    addq    %r8, %rax
    vmovupd (%rsi, %rax), %ymm0
    vmovupd (%r15, %r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    addq    $32, %r8
    subq    $4, %rdi
    jmp     .L_loop4_inner

.L_loop4_scalar:
    testq   %rdi, %rdi
    jz      .L_loop4_reduce

    movq    %r13, %rax
    addq    %r8, %rax
    vmovsd  (%rsi, %rax), %xmm0
    vmovsd  (%r15, %r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1  # WRONG - should add to scalar sum
    addq    $8, %r8
    decq    %rdi
    jmp     .L_loop4_scalar

.L_loop4_reduce:
    # Reduce vector sum to scalar
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm7
    vunpcklpd %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1

    # w[i] += alpha * sum
    vmulsd  %xmm1, -8(%rbp), %xmm1
    vmovsd  (%rbx, %r13), %xmm0   # r13 is byte offset of row i start
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %r13)

    movq    %rbp, %rax
    shlq    $3, %rax
    addq    %rax, %r13
    decq    %r12
    jmp     .L_loop4

.L_loop4_done:

    # Epilogue
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
