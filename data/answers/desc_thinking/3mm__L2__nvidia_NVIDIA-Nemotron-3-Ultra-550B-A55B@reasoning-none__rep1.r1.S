.globl mm3
.type mm3,@function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save register arguments to stack frame
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # Save stack arguments to stack frame
    # 16(%rbp)=ret, 24(%rbp)=A, 32(%rbp)=B, 40(%rbp)=F, 48(%rbp)=C, 56(%rbp)=D, 64(%rbp)=G
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)   # A
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)   # B
    movq    40(%rbp), %rax
    movq    %rax, -72(%rbp)   # F
    movq    48(%rbp), %rax
    movq    %rax, -80(%rbp)   # C
    movq    56(%rbp), %rax
    movq    %rax, -88(%rbp)   # D
    movq    64(%rbp), %rax
    movq    %rax, -96(%rbp)   # G

    # ============================================================
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    movq    -8(%rbp), %rbx    # ni
    testq   %rbx, %rbx
    je      .L_step2
    movq    -16(%rbp), %r12   # nj
    testq   %r12, %r12
    je      .L_step2
    movq    -24(%rbp), %r13   # nk
    testq   %r13, %r13
    je      .L_step2

    movq    -56(%rbp), %r14   # A
    movq    -64(%rbp), %r15   # B
    movq    -48(%rbp), %r9    # E

    xorq    %r10, %r10        # r10 = i = 0

.L_i_loop_1:
    movq    %r12, %r11        # r11 = nj limit
    xorq    %r8, %r8          # r8 = j = 0

    # Precompute A_row_base = r14 + r10 * nk * 8
    movq    %r10, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r14        # r14 = A_row_base

    # Precompute E_row_base = r9 + r10 * nj * 8
    movq    %r10, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r9         # r9 = E_row_base

.L_j_loop_1:
    # E[i*nj + j] = sum_k A[i*nk+k] * B[k*nj+j]
    # A_ptr = r14 + k*8 (contiguous)
    # B_ptr = r15 + k * (nj*8) + j*8 (strided by nj)

    leaq    (%r15,%r8,8), %rax     # rax = B_col_base
    movq    %r12, %rdx
    salq    $3, %rdx               # rdx = nj*8 (B_stride)

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r13, %rcx        # rcx = nk limit
    xorq    %r13, %r13        # r13 = k = 0

.L_k_loop_1:
    movq    %rcx, %rdi
    subq    %r13, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup_1

    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r14
    leaq    (%rax,%rdx), %rax
    addq    $4, %r13
    jmp     .L_k_loop_1

.L_k_cleanup_1:
    cmpq    %r13, %rcx
    je      .L_k_done_1
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r13
    cmpq    %r13, %rcx
    je      .L_k_done_1
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r13
    cmpq    %r13, %rcx
    je      .L_k_done_1
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13

.L_k_done_1:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r9,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jne     .L_j_loop_1

    incq    %r10
    cmpq    %rbx, %r10
    jne     .L_i_loop_1

    # Restore E base pointer for Step 3
    movq    -48(%rbp), %r9

.L_step2:
    # ============================================================
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    movq    -16(%rbp), %rbx     # nj
    testq   %rbx, %rbx
    je      .L_step3
    movq    -40(%rbp), %r12     # nm
    testq   %r12, %r12
    je      .L_step3
    movq    -32(%rbp), %r13     # nl
    testq   %r13, %r13
    je      .L_step3

    movq    -80(%rbp), %r14     # C
    movq    -88(%rbp), %r15     # D
    movq    -72(%rbp), %r9      # F

    xorq    %r10, %r10          # i = 0

.L_i_loop_2:
    movq    %r13, %r11          # nl limit
    xorq    %r8, %r8            # j = 0

    # C_row_base = r14 + r10 * nm * 8
    movq    %r10, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r14          # r14 = C_row_base

    # F_row_base = r9 + r10 * nl * 8
    movq    %r10, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r9           # r9 = F_row_base

.L_j_loop_2:
    # F[i*nl + j] = sum_k C[i*nm+k] * D[k*nl+j]
    # C_ptr = r14 + k*8 (contiguous)
    # D_ptr = r15 + k * (nl*8) + j*8 (strided by nl)
    leaq    (%r15,%r8,8), %rax     # rax = D_col_base
    movq    %r13, %rdx
    salq    $3, %rdx               # rdx = nl*8 (D_stride)

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r12, %rcx        # rcx = nm limit
    xorq    %r12, %r12        # r12 = k = 0

.L_k_loop_2:
    movq    %rcx, %rdi
    subq    %r12, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup_2

    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r14
    leaq    (%rax,%rdx), %rax
    addq    $4, %r12
    jmp     .L_k_loop_2

.L_k_cleanup_2:
    cmpq    %r12, %rcx
    je      .L_k_done_2
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r12
    cmpq    %r12, %rcx
    je      .L_k_done_2
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r12
    cmpq    %r12, %rcx
    je      .L_k_done_2
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r12

.L_k_done_2:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r9,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jne     .L_j_loop_2

    incq    %r10
    cmpq    %rbx, %r10
    jne     .L_i_loop_2

    # Prepare pointers for Step 3
    movq    -48(%rbp), %r10   # E base (A*B)
    movq    -72(%rbp), %r11   # F base (C*D)
    movq    -96(%rbp), %r12   # G base
    movq    -8(%rbp), %rbx    # ni
    movq    -32(%rbp), %r13   # nl
    movq    -16(%rbp), %r14   # nj (common dim)

.L_step3:
    # ============================================================
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    testq   %rbx, %rbx
    je      .L_done
    testq   %r13, %r13
    je      .L_done
    testq   %r14, %r14
    je      .L_done

    xorq    %r15, %r15        # i = 0

.L_i_loop_3:
    movq    %r13, %r8         # nl limit
    xorq    %r9, %r9          # j = 0

    # E_row_base = r10 + r15 * nj * 8
    movq    %r15, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r10        # r10 = E_row_base

    # G_row_base = r12 + r15 * nl * 8
    movq    %r15, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r12        # r12 = G_row_base

.L_j_loop_3:
    # G[i*nl + j] = sum_k E[i*nj+k] * F[k*nl+j]
    # E_ptr = r10 + k*8 (contiguous)
    # F_ptr = r11 + k * (nl*8) + j*8 (strided by nl)
    leaq    (%r11,%r9,8), %rax     # rax = F_col_base
    movq    %r13, %rdx
    salq    $3, %rdx               # rdx = nl*8 (F_stride)

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r14, %rcx        # rcx = nj limit
    xorq    %r14, %r14        # r14 = k = 0

.L_k_loop_3:
    movq    %rcx, %rdi
    subq    %r14, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup_3

    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r10
    leaq    (%rax,%rdx), %rax
    addq    $4, %r14
    jmp     .L_k_loop_3

.L_k_cleanup_3:
    cmpq    %r14, %rcx
    je      .L_k_done_3
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r14
    cmpq    %r14, %rcx
    je      .L_k_done_3
    addq    $8, %r10
    leaq    (%rax,%rdx), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r14
    cmpq    %r14, %rcx
    je      .L_k_done_3
    addq    $8, %r10
    leaq    (%rax,%rdx), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r14

.L_k_done_3:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r8, %r9
    jne     .L_j_loop_3

    incq    %r15
    cmpq    %rbx, %r15
    jne     .L_i_loop_3

.L_done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
