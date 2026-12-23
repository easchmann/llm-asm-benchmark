.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th through 12th)
    # After 6 pushes, stack layout: return address at 48(%rsp), then args at 56,64,72,80,88,96
    movq    56(%rsp), %r10      # A
    movq    64(%rsp), %r11      # B
    movq    72(%rsp), %r12      # F
    movq    80(%rsp), %r13      # C
    movq    88(%rsp), %r14      # D
    movq    96(%rsp), %r15      # G

    # Registers now:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # %r10 = A, %r11 = B, %r12 = F, %r13 = C, %r14 = D, %r15 = G

    # ------------------------------------------------------------------
    # Matmul 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # Save registers not needed for this matmul
    pushq   %rcx                # nl
    pushq   %r8                 # nm
    pushq   %r12                # F
    pushq   %r13                # C
    pushq   %r14                # D
    pushq   %r15                # G

    # %rdi=ni, %rsi=nj, %rdx=nk, %r10=A, %r11=B, %r9=E
    # Free: %rax,%rbx,%rcx,%r8,%r12,%r13,%r14,%r15,%rbp
    movq    %rsi, %r15
    shlq    $3, %r15            # %r15 = nj * 8

    xorq    %rax, %rax          # i = 0
.L_i_loop1:
    # A_row_base = A + i * nk * 8
    movq    %rax, %rbp
    imulq   %rdx, %rbp
    leaq    (%r10, %rbp, 8), %r12

    # E_row_base = E + i * nj * 8
    movq    %rax, %rbp
    imulq   %rsi, %rbp
    leaq    (%r9, %rbp, 8), %r13

    xorq    %rbx, %rbx          # j = 0
.L_j_loop1:
    leaq    (%r11, %rbx, 8), %r14   # B_col_base
    movq    %r14, %r8               # B_ptr
    xorpd   %xmm0, %xmm0            # accumulator
    xorq    %rcx, %rcx              # k = 0
.L_k_loop1:
    movsd   (%r12, %rcx, 8), %xmm1
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r15, %r8               # B_ptr += nj*8
    incq    %rcx
    cmpq    %rdx, %rcx
    jne     .L_k_loop1

    movsd   %xmm0, (%r13, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jne     .L_j_loop1

    incq    %rax
    cmpq    %rdi, %rax
    jne     .L_i_loop1

    # Restore saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r8
    popq    %rcx

    # ------------------------------------------------------------------
    # Matmul 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    pushq   %rdi                # ni
    pushq   %rdx                # nk
    pushq   %r10                # A
    pushq   %r11                # B
    pushq   %r9                 # E
    pushq   %r15                # G

    # %rsi=nj, %r8=nm, %rcx=nl, %r13=C, %r14=D, %r12=F
    # Free: %rax,%rbx,%rbp,%rdi,%rdx,%r9,%r10,%r11,%r15
    movq    %rcx, %rdx          # nl -> %rdx
    movq    %rdx, %r15
    shlq    $3, %r15            # %r15 = nl * 8

    xorq    %rax, %rax          # i = 0
.L_i_loop2:
    # C_row_base = C + i * nm * 8
    movq    %rax, %rbp
    imulq   %r8, %rbp
    leaq    (%r13, %rbp, 8), %r10

    # F_row_base = F + i * nl * 8
    movq    %rax, %rbp
    imulq   %rdx, %rbp
    leaq    (%r12, %rbp, 8), %r11

    xorq    %rbx, %rbx          # j = 0
.L_j_loop2:
    leaq    (%r14, %rbx, 8), %r9    # D_col_base
    movq    %r9, %rdi               # D_ptr
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx              # k = 0
.L_k_loop2:
    movsd   (%r10, %rcx, 8), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r15, %rdi              # D_ptr += nl*8
    incq    %rcx
    cmpq    %r8, %rcx               # k < nm
    jne     .L_k_loop2

    movsd   %xmm0, (%r11, %rbx, 8)
    incq    %rbx
    cmpq    %rdx, %rbx              # j < nl
    jne     .L_j_loop2

    incq    %rax
    cmpq    %rsi, %rax              # i < nj
    jne     .L_i_loop2

    popq    %r15
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %rdx
    popq    %rdi

    # ------------------------------------------------------------------
    # Matmul 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    pushq   %rdx                # nk
    pushq   %r8                 # nm
    pushq   %r10                # A
    pushq   %r11                # B
    pushq   %r13                # C
    pushq   %r14                # D

    # %rdi=ni, %rsi=nj, %rcx=nl, %r9=E, %r12=F, %r15=G
    # Free: %rax,%rbx,%rbp,%rdx,%r8,%r10,%r11,%r13,%r14
    movq    %rcx, %rdx          # nl -> %rdx
    movq    %rdx, %r10
    shlq    $3, %r10            # %r10 = nl * 8

    xorq    %rax, %rax          # i = 0
.L_i_loop3:
    # E_row_base = E + i * nj * 8
    movq    %rax, %rbp
    imulq   %rsi, %rbp
    leaq    (%r9, %rbp, 8), %r11

    # G_row_base = G + i * nl * 8
    movq    %rax, %rbp
    imulq   %rdx, %rbp
    leaq    (%r15, %rbp, 8), %r13

    xorq    %rbx, %rbx          # j = 0
.L_j_loop3:
    leaq    (%r12, %rbx, 8), %r8    # F_col_base
    movq    %r8, %r14               # F_ptr
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx              # k = 0
.L_k_loop3:
    movsd   (%r11, %rcx, 8), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r10, %r14              # F_ptr += nl*8
    incq    %rcx
    cmpq    %rsi, %rcx              # k < nj
    jne     .L_k_loop3

    movsd   %xmm0, (%r13, %rbx, 8)
    incq    %rbx
    cmpq    %rdx, %rbx              # j < nl
    jne     .L_j_loop3

    incq    %rax
    cmpq    %rdi, %rax              # i < ni
    jne     .L_i_loop3

    popq    %r14
    popq    %r13
    popq    %r11
    popq    %r10
    popq    %r8
    popq    %rdx

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

.size mm3, .-mm3
