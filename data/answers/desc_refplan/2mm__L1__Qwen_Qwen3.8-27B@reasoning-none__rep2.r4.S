    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments: B, C, D
    movq    56(%rsp), %r10    # B
    movq    64(%rsp), %r11    # C
    movq    72(%rsp), %r12    # D

    # Save sizes
    movq    %rdi, %r13        # r13 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r15        # r15 = nk
    movq    %rcx, %rbx        # rbx = nl
    # r8 = tmp, r9 = A
    # xmm0 = alpha, xmm1 = beta

    # ==================== PHASE 1: tmp = alpha * A * B ====================
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

    xorl    %esi, %esi        # i = 0
.Lp1_i:
    cmpq    %r13, %rsi
    jge     .Lp2_start

    # A_row_i = A + i * nk
    movq    %rsi, %rax
    imulq   %r15, %rax        # rax = i * nk
    leaq    (%r9,%rax,8), %r14    # r14 = &A[i][0]

    # tmp_row_i = tmp + i * nj
    movq    %rsi, %rax
    imulq   %r14, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r12_temp   # Can't use r12, it's D. Let me use different regs

    # Let me use: r14 = A_row_i pointer, and compute tmp_row in a temp
    # Actually let me use r12 for tmp_row_i, but r12 is D. Let me use rbp or r15... r15 is nk.
    # Let me reassign: I'll compute tmp_row_i and store it, using a register not needed for loop vars.

    # Use: rbx is nl (needed in phase 2), r10=B, r11=C, r12=D
    # Available: rax, rcx, rdx, rdi, rsi, rbp, r14, r15
    # r13=ni, r14=nj, r15=nk, rbx=nl
    # Let me use rdx as a temp for tmp_row_i

    movq    %rsi, %rax
    imulq   %r14, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %rdx    # rdx = &tmp[i][0]

    # r14 = &A[i][0], rdx = &tmp[i][0]
    xorl    %ebp, %ebp        # j = 0
.Lp1_j:
    cmpq    %r14, %rbp
    jge     .Lp1_next_i

    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # Initialize accumulator
    xorps   %xmm6, %xmm6
    xorl    %eax, %eax        # k = 0
.Lp1_k:
    cmpq    %r15, %rax
    jge     .Lp1_store_j

    # Load A[i][k]
    movsd   (%r14,%rax,8), %xmm7    # xmm7 = A[i][k]

    # Load B[k][j]
    # B[k][j] is at B + (k * nj + j) * 8
    movq    %rax, %rcx
    imulq   %r14, %rcx        # rcx = k * nj
    addq    %rbp, %rcx        # rcx = k * nj + j
    leaq    (%r10,%rcx,8), %rcx   # rcx = &B[k][j]
    movsd   (%rcx), %xmm8     # xmm8 = B[k][j]

    # Accumulate: xmm6 += A[i][k] * B[k][j]
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rax
    jmp     .Lp1_k

.Lp1_store_j:
    # tmp[i][j] = alpha * xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm6, (%rdx,%rbp,8)

    incq    %rbp
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %rsi
    jmp     .Lp1_i

    # ==================== PHASE 2: D = beta * D + tmp * C ====================
    # For each i in [0, ni):
    #   For each j in [0, nl):
    #     D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]

.Lp2_start:
    xorl    %esi, %esi        # i = 0
.Lp2_i:
    cmpq    %r13, %rsi
    jge     .Ldone

    # tmp_row_i = tmp + i * nj
    movq    %rsi, %rax
    imulq   %r14, %rax        # rax = i * nj
    leaq    (%r8,%rax,8), %r14    # r14 = &tmp[i][0]

    # D_row_i = D + i * nl
    movq    %rsi, %rax
    imulq   %rbx, %rax        # rax = i * nl
    leaq    (%r12,%rax,8), %rdx    # rdx = &D[i][0]

    # First scale D row by beta
    xorl    %ebp, %ebp        # j = 0
.Lp2_scale:
    cmpq    %rbx, %rbp
    jge     .Lp2_acc_start

    movsd   (%rdx,%rbp,8), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%rdx,%rbp,8)

    incq    %rbp
    jmp     .Lp2_scale

.Lp2_acc_start:
    # Now for each j in [0, nl): D[i][j] += sum_k tmp[i][k] * C[k][j]
    xorl    %ebp, %ebp        # j = 0
.Lp2_j:
    cmpq    %rbx, %rbp
    jge     .Lp2_next_i

    # Accumulate: acc = sum_k tmp[i][k] * C[k][j]
    xorps   %xmm6, %xmm6
    xorl    %eax, %eax        # k = 0
.Lp2_k:
    cmpq    %r14, %rax
    jge     .Lp2_add_j

    # Load tmp[i][k]
    movsd   (%r14,%rax,8), %xmm7    # xmm7 = tmp[i][k]

    # Load C[k][j]
    # C[k][j] is at C + (k * nl + j) * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx        # rcx = k * nl
    addq    %rbp, %rcx        # rcx = k * nl + j
    leaq    (%r11,%rcx,8), %rcx   # rcx = &C[k][j]
    movsd   (%rcx), %xmm8     # xmm8 = C[k][j]

    # Accumulate
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rax
    jmp     .Lp2_k

.Lp2_add_j:
    # D[i][j] += acc
    addsd   %xmm6, (%rdx,%rbp,8)

    incq    %rbp
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %rsi
    jmp     .Lp2_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
