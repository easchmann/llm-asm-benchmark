    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Arguments (System V AMD64):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    #   8(%rsp) = w
    #   16(%rsp) = x
    #   24(%rsp) = y
    #   32(%rsp) = z

    # Move array pointers to callee-saved registers to avoid being trampled.
    movq    %rsi, %r10          # r10 = &A
    movq    8(%rsp), %r11       # r11 = &w
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Adjust Stack:
    #   32(%rsp) = &w
    #   40(%rsp) = &x
    #   48(%rsp) = &y
    #   56(%rsp) = &z

.Lgemver_start:

    # Initialize loop counters
    xorl    %eax, %eax          # i = 0

# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
.Lphase1_row_loop:
    movslq  %eax, %r12          # r12 = i (sign-extended for imul)
    movq    %r12, %r13
    imulq   %rdi, %r13          # r13 = i * n

    # Compute A Row Pointer
    leaq    (%r10, %r13, 8), %rbp   # rbp = &A[i*n]

    # Load scalar values for row i
    vmovsd  (%rdx, %r12, 8), %xmm8  # xmm8 = u1[i]
    vmovsd  (%r8,  %r12, 8), %xmm9  # xmm9 = u2[i]

    # Shift input pointer registers to avoid clobbering
    # We need to use y and z in later phases, so save them or use relative addressing.
    # Since we saved stack, we can access them relative to rsp.
    # But v1 and v2 are in rcx and r9.
    # Let's keep rcx (v1) and r9 (v2) as is.

    xorl    %ebx, %ebx          # j = 0

.Lphase1_col_loop:
    # Check bounds
    cmpl    %edi, %ebx
    jge     .Lphase1_row_done   # if j >= n, next row

    movslq  %ebx, %r13          # r13 = j
    leaq    (%rcx, %r13, 8), %rsi # rsi = &v1[j]
    leaq    (%r9,  %r13, 8), %r12 # r12 = &v2[j] (R12 is free inside row loop)

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmovsd  (%rsi), %xmm10          # v1[j]
    vmulsd  %xmm8, %xmm10, %xmm10   # u1[i] * v1[j]
    vmovsd  (%r12), %xmm11          # v2[j]
    vmulsd  %xmm9, %xmm11, %xmm11   # u2[i] * v2[j]
    vaddsd  %xmm11, %xmm10, %xmm10  # sum

    # Update A[i][j]
    vaddsd  (%rbp, %r13, 8), %xmm10, %xmm11
    vmovsd  %xmm11, (%rbp, %r13, 8)

    incl    %ebx
    jmp     .Lphase1_col_loop

.Lphase1_row_done:
    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase1_row_loop


    # Phase 2: x[i] += beta * sum over j of A[j][i] * y[j]
    # Note: accessing A column by column is strided (cache unfriendly),
    # but we follow the definition.

    # Save vectors v1, v2 (we don't need them anymore? Wait, Phase 1 is done. Yes.)
    # We need y (24(%rsp)) and z (32(%rsp)), x (16(%rsp)), w (8(%rsp)).
    # Let's reload pointers to standard regs for clarity.
    movq    48(%rsp), %r8       # r8 = y (wait, stacks shifted by 32 bytes? No.)
    # Let's re-verify stack offsets.
    # Push 4 regs (32 bytes).
    # Original:
    # 8(%rsp) = w
    # 16(%rsp) = x
    # 24(%rsp) = y
    # 32(%rsp) = z
    # Current:
    # 8+32 = 40(%rsp) = w
    # 16+32 = 48(%rsp) = x
    # 24+32 = 56(%rsp) = y
    # 32+32 = 64(%rsp) = z

    movq    56(%rsp), %r8       # r8 = &y
    movq    48(%rsp), %r9       # r9 = &x
    movq    64(%rsp), %r12      # r12 = &z

    xorl    %eax, %eax          # i = 0

.Lphase2_loop_i:
    # Compute x index
    movslq  %eax, %r13
    leaq    (%r9, %r13, 8), %rsi # rsi = &x[i]

    # Accumulate sum A[j][i] * y[j]
    vxorpd  %xmm2, %xmm2, %xmm2  # sum = 0.0

    # Iteration over j
    xorl    %ebx, %ebx           # j = 0

.Lphase2_loop_j:
    cmpl    %edi, %ebx
    jge     .Lphase2_update_x

    movslq  %ebx, %r13           # r13 = j
    imulq   %rdi, %r13           # r13 = j * n

    # A[j][i] = A[j*n + i]
    # Index calculation: (r13 + eax) * 8 + base
    leal    (%r13, %eax), %ebp   # ebp = j*n + i
    vmovsd  (%r10, %rbp, 8), %xmm3 # A[j][i]
    vmovsd  (%r8, %r13, 8), %xmm4  # y[j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incl    %ebx
    jmp     .Lphase2_loop_j

.Lphase2_update_x:
    vmulsd  %xmm1, %xmm2, %xmm2  # * beta
    vaddsd  (%rsi), %xmm2, %xmm2 # + old x[i]
    vmovsd  %xmm2, (%rsi)

    # Phase 3: x[i] += z[i]
    vmovsd  (%r12, %r13, 8), %xmm3 # Wait, r13 was used inside loop. Need index i.
    # Reload index i. It's in eax.
    movslq  %eax, %r13
    vmovsd  (%r12, %r13, 8), %xmm3 # z[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)

    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase2_loop_i


    # Phase 4: w[i] += alpha * sum over j of A[i][j] * x[j]

    movq    40(%rsp), %r8       # r8 = &w
    # r9 is still &x
    # r10 is &A

    xorl    %eax, %eax          # i = 0

.Lphase4_loop_i:
    movslq  %eax, %r13
    imulq   %rdi, %r13          # r13 = i*n

    # Accumulate sum A[i][j] * x[j]
    vxorpd  %xmm2, %xmm2, %xmm2

    xorl    %ebx, %ebx          # j = 0

.Lphase4_loop_j:
    cmpl    %edi, %ebx
    jge     .Lphase4_update_w

    movslq  %ebx, %ebp          # ebp = j

    # A[i][j] = A[i*n + j]
    # Index: (r13 + ebp) * 8 + base
    leal    (%r13, %ebp), %ecx
    vmovsd  (%r10, %rcx, 8), %xmm3
    vmovsd  (%r9, %rbp, 8), %xmm4 # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incl    %ebx
    jmp     .Lphase4_loop_j

.Lphase4_update_w:
    vmulsd  %xmm0, %xmm2, %xmm2   # * alpha
    vaddsd  (%r8, %r13, 8), %xmm2, %xmm2 # + old w[i]
    vmovsd  %xmm2, (%r8, %r13, 8)

    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase4_loop_i


    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
