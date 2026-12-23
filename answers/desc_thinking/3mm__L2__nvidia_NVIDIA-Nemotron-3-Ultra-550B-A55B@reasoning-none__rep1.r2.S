.globl mm3
.type mm3,@function
mm3:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save register arguments to local stack slots
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # Save stack arguments to local stack slots
    # Stack frame: 0(%rbp)=old rbp, 8(%rbp)=ret addr, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)   # A
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)   # B
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)   # F
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)   # C
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)   # D
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)   # G

    # ============================================================
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    movq    -8(%rbp), %rsi    # ni
    testq   %rsi, %rsi
    je      .L_step2
    movq    -16(%rbp), %rdi   # nj
    testq   %rdi, %rdi
    je      .L_step2
    movq    -24(%rbp), %rdx   # nk
    testq   %rdx, %rdx
    je      .L_step2

    movq    -56(%rbp), %r10   # A base
    movq    -64(%rbp), %r11   # B base
    movq    -48(%rbp), %r8    # E base
    xorq    %r9, %r9          # i = 0

.L_i_loop_1:
    xorq    %rcx, %rcx        # j = 0
    movq    -16(%rbp), %rax   # nj
    salq    $3, %rax          # nj * 8
    movq    %rax, %r12        # B_stride = nj*8
    movq    %r9, %rax
    imulq   -24(%rbp), %rax   # i * nk
    salq    $3, %rax          # i * nk * 8
    addq    %r10, %rax        # A_row_ptr = A + i * nk * 8
    movq    %rax, %r10        # A_row_ptr

    movq    %r9, %rax
    imulq   -16(%rbp), %rax   # i * nj
    salq    $3, %rax          # i * nj * 8
    addq    %r8, %rax         # E_row_ptr = E + i * nj * 8

.L_j_loop_1:
    # E[i*nj + j] = sum_k A[i*nk+k] * B[k*nj+j]
    leaq    (%r11,%rcx,8), %rax   # B_col_ptr = B + j*8
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    -24(%rbp), %rbx       # nk
    xorq    %r13, %r13            # k = 0

.L_k_loop_1:
    movq    %rbx, %r14
    subq    %r13, %r14
    cmpq    $4, %r14
    jl      .L_k_cleanup_1

    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r10
    leaq    (%rax,%r12), %rax
    addq    $4, %r13
    jmp     .L_k_loop_1

.L_k_cleanup_1:
    cmpq    %r13, %rbx
    je      .L_k_done_1
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_1
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_1
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13

.L_k_done_1:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rcx
    cmpq    -16(%rbp), %rcx
    jne     .L_j_loop_1

    incq    %r9
    cmpq    -8(%rbp), %r9
    jne     .L_i_loop_1

.L_step2:
    # ============================================================
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    movq    -16(%rbp), %rsi   # nj
    testq   %rsi, %rsi
    je      .L_step3
    movq    -40(%rbp), %rdi   # nm
    testq   %rdi, %rdi
    je      .L_step3
    movq    -32(%rbp), %rdx   # nl
    testq   %rdx, %rdx
    je      .L_step3

    movq    -80(%rbp), %r10   # C base
    movq    -88(%rbp), %r11   # D base
    movq    -72(%rbp), %r8    # F base
    xorq    %r9, %r9          # i = 0

.L_i_loop_2:
    xorq    %rcx, %rcx        # j = 0
    movq    -32(%rbp), %rax   # nl
    salq    $3, %rax          # nl * 8
    movq    %rax, %r12        # D_stride = nl*8
    movq    %r9, %rax
    imulq   -40(%rbp), %rax   # i * nm
    salq    $3, %rax          # i * nm * 8
    addq    %r10, %rax        # C_row_ptr = C + i * nm * 8
    movq    %rax, %r10        # C_row_ptr

    movq    %r9, %rax
    imulq   -32(%rbp), %rax   # i * nl
    salq    $3, %rax          # i * nl * 8
    addq    %r8, %rax         # F_row_ptr = F + i * nl * 8

.L_j_loop_2:
    # F[i*nl + j] = sum_k C[i*nm+k] * D[k*nl+j]
    leaq    (%r11,%rcx,8), %rax   # D_col_ptr = D + j*8
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    -40(%rbp), %rbx       # nm
    xorq    %r13, %r13            # k = 0

.L_k_loop_2:
    movq    %rbx, %r14
    subq    %r13, %r14
    cmpq    $4, %r14
    jl      .L_k_cleanup_2

    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r10
    leaq    (%rax,%r12), %rax
    addq    $4, %r13
    jmp     .L_k_loop_2

.L_k_cleanup_2:
    cmpq    %r13, %rbx
    je      .L_k_done_2
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_2
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_2
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13

.L_k_done_2:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rcx
    cmpq    -32(%rbp), %rcx
    jne     .L_j_loop_2

    incq    %r9
    cmpq    -16(%rbp), %r9
    jne     .L_i_loop_2

.L_step3:
    # ============================================================
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    movq    -8(%rbp), %rsi    # ni
    testq   %rsi, %rsi
    je      .L_done
    movq    -32(%rbp), %rdi   # nl
    testq   %rdi, %rdi
    je      .L_done
    movq    -16(%rbp), %rdx   # nj
    testq   %rdx, %rdx
    je      .L_done

    movq    -48(%rbp), %r10   # E base
    movq    -72(%rbp), %r11   # F base
    movq    -96(%rbp), %r8    # G base
    xorq    %r9, %r9          # i = 0

.L_i_loop_3:
    xorq    %rcx, %rcx        # j = 0
    movq    -32(%rbp), %rax   # nl
    salq    $3, %rax          # nl * 8
    movq    %rax, %r12        # F_stride = nl*8
    movq    %r9, %rax
    imulq   -16(%rbp), %rax   # i * nj
    salq    $3, %rax          # i * nj * 8
    addq    %r10, %rax        # E_row_ptr = E + i * nj * 8
    movq    %rax, %r10        # E_row_ptr

    movq    %r9, %rax
    imulq   -32(%rbp), %rax   # i * nl
    salq    $3, %rax          # i * nl * 8
    addq    %r8, %rax         # G_row_ptr = G + i * nl * 8

.L_j_loop_3:
    # G[i*nl + j] = sum_k E[i*nj+k] * F[k*nl+j]
    leaq    (%r11,%rcx,8), %rax   # F_col_ptr = F + j*8
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    -16(%rbp), %rbx       # nj
    xorq    %r13, %r13            # k = 0

.L_k_loop_3:
    movq    %rbx, %r14
    subq    %r13, %r14
    cmpq    $4, %r14
    jl      .L_k_cleanup_3

    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r10), %xmm4
    leaq    (%rax,%r12), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r10
    leaq    (%rax,%r12), %rax
    addq    $4, %r13
    jmp     .L_k_loop_3

.L_k_cleanup_3:
    cmpq    %r13, %rbx
    je      .L_k_done_3
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_3
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r13
    cmpq    %r13, %rbx
    je      .L_k_done_3
    addq    $8, %r10
    leaq    (%rax,%r12), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13

.L_k_done_3:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rcx
    cmpq    -32(%rbp), %rcx
    jne     .L_j_loop_3

    incq    %r9
    cmpq    -8(%rbp), %r9
    jne     .L_i_loop_3

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
