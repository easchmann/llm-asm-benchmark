.text
.global atax
.type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdx, %r10          # r10 = A base
    movq    %rcx, %r11          # r11 = x base
    movq    %r9, %r12           # r12 = tmp base
    movq    %rdi, %r13          # r13 = m
    movq    %rsi, %r14          # r14 = n
    movq    %r8, %r15           # r15 = y base

    # ---- Compute tmp = A * x ----
    xorq    %rax, %rax          # row index i = 0
.L_row_loop:
    cmpq    %r13, %rax
    jge     .L_row_loop_end

    vmovapd %ymm0, %ymm1        # ymm1 = sum vector (4 doubles)
    xorq    %rbx, %rbx          # col index j = 0

    # Vectorized inner loop (step 4)
    movq    %r14, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    testq   %rcx, %rcx
    jz      .L_row_scalar

.L_row_vec:
    vmovupd (%r10,%rbx,8), %ymm2   # load A[i][j..j+3]
    vmovupd (%r11,%rbx,8), %ymm3   # load x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2    # Aij * xj
    vaddpd  %ymm2, %ymm1, %ymm1    # accumulate
    addq    $4, %rbx
    decq    %rcx
    jnz     .L_row_vec

    # Horizontal sum of ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd  %xmm1, (%r12,%rax,8)   # store tmp[i]

    # Scalar remainder
.L_row_scalar:
    movq    %r14, %rcx
    andq    $3, %rcx              # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_row_done

    # FIX: Initialize scalar sum to 0.0 (was loading uninitialized tmp[i])
    vxorpd  %xmm4, %xmm4, %xmm4   # xmm4 = 0.0
.L_row_scalar_loop:
    vmovsd  (%r10,%rbx,8), %xmm2
    vmovsd  (%r11,%rbx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $1, %rbx
    decq    %rcx
    jnz     .L_row_scalar_loop
    vmovsd  %xmm4, (%r12,%rax,8)

.L_row_done:
    # FIX: Reset A pointer for next row (was accumulating across rows)
    leaq    (%rdx,%rax,8), %r10
    leaq    (%r10,%r14,8), %r10   # r10 = A + (i+1)*n
    incq    %rax
    jmp     .L_row_loop

.L_row_loop_end:

    # ---- Compute y = A^T * tmp ----
    # Initialize y to zero
    xorq    %rax, %rax
    movq    %r14, %rcx
    shrq    $1, %rcx              # process 2 doubles per iter
    testq   %rcx, %rcx
    jz      .L_y_init_scalar
.L_y_init_vec:
    vmovapd %ymm0, (%r15,%rax,8)
    addq    $2, %rax
    decq    %rcx
    jnz     .L_y_init_vec
.L_y_init_scalar:
    testb   $1, %r14b
    jz      .L_y_init_done
    vmovsd  %xmm0, (%r15,%rax,8)
.L_y_init_done:

    # For each row i: y += tmp[i] * A[i][:]
    xorq    %rax, %rax            # i = 0
    movq    %r9, %r10             # r10 = tmp base
    movq    %rdx, %r11            # r11 = A base
.L_outer_loop:
    cmpq    %r13, %rax
    jge     .L_outer_end

    vmovsd  (%r10,%rax,8), %xmm5  # tmp[i]
    vbroadcastsd %xmm5, %ymm5     # ymm5 = [tmp[i], tmp[i], tmp[i], tmp[i]]
    xorq    %rbx, %rbx            # j = 0

    movq    %r14, %rcx
    shrq    $2, %rcx              # n/4
    testq   %rcx, %rcx
    jz      .L_inner_scalar

.L_inner_vec:
    vmovupd (%r11,%rbx,8), %ymm2  # A[i][j..j+3]
    vmovupd (%r15,%rbx,8), %ymm3  # y[j..j+3]
    vfmadd231pd %ymm5, %ymm2, %ymm3  # y += tmp[i] * A
    vmovupd %ymm3, (%r15,%rbx,8)
    addq    $4, %rbx
    decq    %rcx
    jnz     .L_inner_vec

.L_inner_scalar:
    movq    %r14, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_inner_done
.L_inner_scalar_loop:
    vmovsd  (%r11,%rbx,8), %xmm2
    vmovsd  (%r15,%rbx,8), %xmm3
    vfmadd231sd %xmm5, %xmm2, %xmm3
    vmovsd  %xmm3, (%r15,%rbx,8)
    addq    $1, %rbx
    decq    %rcx
    jnz     .L_inner_scalar_loop

.L_inner_done:
    leaq    (%r11,%r14,8), %r11   # next row of A
    incq    %rax
    jmp     .L_outer_loop

.L_outer_end:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax
