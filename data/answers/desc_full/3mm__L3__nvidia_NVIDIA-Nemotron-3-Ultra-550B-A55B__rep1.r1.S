# x86-64 assembly for mm3: G = (A*B) * (C*D)
# Uses AVX2 (256-bit) for double precision.
# System V AMD64 calling convention.
# No external calls, all sizes runtime.

.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment for dimensions (callee-saved)
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm

    # Register assignment for pointers (caller-saved)
    movq    %r9,  %r8         # E
    movq    16(%rbp), %r9     # A
    movq    24(%rbp), %r10    # B
    movq    32(%rbp), %r11    # F
    movq    40(%rbp), %rdi    # C
    movq    48(%rbp), %rsi    # D
    movq    56(%rbp), %rdx    # G

    # =========================================================
    # 1) E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # =========================================================
    # Zero E (ni rows, nj columns)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax                # ni
    testq   %rax, %rax
    jz      .after_zero_E
    movq    %r8, %rdi                 # E base
.zero_E_outer:
    movq    %r13, %rcx                # nj
    xorq    %rsi, %rsi                # column index
.zero_E_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_E_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_E_inner_vec
.zero_E_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_E_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_E_inner_scalar
.zero_E_row_done:
    leaq    (%rdi,%r13,8), %rdi       # advance by nj*8 (stride_E)
    decq    %rax
    jnz     .zero_E_outer
.after_zero_E:

    # Multiply A * B -> E
    # Registers:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %r8  = E base, %r9 = A base, %r10 = B base
    # %rax = k, %rcx = i, %rdx = j, %rsi = A_elem_ptr, %rdi = B_row, %r11 = E_row
    # %rbp = vector count (scratch)
    xorq    %rax, %rax                # k = 0
.loop_k1:
    cmpq    %r14, %rax
    jge     .end_loop_k1

    # A_elem_ptr = A + k*8 (start of column k)
    leaq    (%r9,%rax,8), %rsi
    # B_row = B + k * (nj*8)
    imulq   %r13, %rax, %rbp          # %rbp = k * nj
    leaq    (%r10,%rbp,8), %rdi       # B_row
    # E_row = E base
    movq    %r8, %r11

    xorq    %rcx, %rcx                # i = 0
.loop_i1:
    cmpq    %r12, %rcx
    jge     .end_loop_i1

    vmovsd  (%rsi), %xmm1             # load x_ik
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over j (4 doubles per iteration)
    movq    %r13, %rbp                # nj
    shrq    $2, %rbp                  # vector_count = nj/4
    xorq    %rdx, %rdx                # j = 0
    testq   %rbp, %rbp
    jz      .scalar_loop_j1
.vec_loop_j1:
    vmovupd (%r11,%rdx,8), %ymm2
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_j1

.scalar_loop_j1:
    # Remainder: nj % 4
    movq    %r13, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_j1
.scalar_body_j1:
    vmovsd  (%r11,%rdx,8), %xmm2
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_j1

.end_loop_j1:
    # Advance pointers for next row
    addq    %r14, %rsi                # A_elem_ptr += nk*8 (stride_A)
    leaq    (%r11,%r13,8), %r11       # E_row += nj*8 (stride_E)
    incq    %rcx
    jmp     .loop_i1

.end_loop_i1:
    incq    %rax
    jmp     .loop_k1

.end_loop_k1:

    # =========================================================
    # 2) F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # =========================================================
    # Zero F (nj rows, nl columns)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rax                # nj
    testq   %rax, %rax
    jz      .after_zero_F
    movq    %r11, %rdi                # F base
.zero_F_outer:
    movq    %r15, %rcx                # nl
    xorq    %rsi, %rsi
.zero_F_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_F_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_F_inner_vec
.zero_F_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_F_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_F_inner_scalar
.zero_F_row_done:
    leaq    (%rdi,%r15,8), %rdi       # advance by nl*8 (stride_F)
    decq    %rax
    jnz     .zero_F_outer
.after_zero_F:

    # Multiply C * D -> F
    # Registers:
    # %r13 = nj, %rbx = nm, %r15 = nl
    # %rdi = C base, %rsi = D base, %r11 = F base
    # %rax = m, %rcx = j, %rdx = l, %r8 = C_elem_ptr, %r9 = D_row, %r10 = F_row
    xorq    %rax, %rax                # m = 0
.loop_m2:
    cmpq    %rbx, %rax
    jge     .end_loop_m2

    # C_elem_ptr = C + m*8
    leaq    (%rdi,%rax,8), %r8
    # D_row = D + m * (nl*8)
    imulq   %r15, %rax, %rbp
    leaq    (%rsi,%rbp,8), %r9
    # F_row = F base
    movq    %r11, %r10

    xorq    %rcx, %rcx                # j = 0
.loop_j2:
    cmpq    %r13, %rcx
    jge     .end_loop_j2

    vmovsd  (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized over l
    movq    %r15, %rbp                # nl
    shrq    $2, %rbp
    xorq    %rdx, %rdx
    testq   %rbp, %rbp
    jz      .scalar_loop_l2
.vec_loop_l2:
    vmovupd (%r10,%rdx,8), %ymm2
    vmovupd (%r9,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_l2

.scalar_loop_l2:
    movq    %r15, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_l2
.scalar_body_l2:
    vmovsd  (%r10,%rdx,8), %xmm2
    vmovsd  (%r9,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_l2

.end_loop_l2:
    addq    %rbx, %r8                 # C_elem_ptr += nm*8 (stride_C)
    leaq    (%r10,%r15,8), %r10       # F_row += nl*8 (stride_F)
    incq    %rcx
    jmp     .loop_j2

.end_loop_j2:
    incq    %rax
    jmp     .loop_m2

.end_loop_m2:

    # =========================================================
    # 3) G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # =========================================================
    # Zero G (ni rows, nl columns)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax                # ni
    testq   %rax, %rax
    jz      .after_zero_G
    movq    %rdx, %rdi                # G base
.zero_G_outer:
    movq    %r15, %rcx                # nl
    xorq    %rsi, %rsi
.zero_G_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_G_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_G_inner_vec
.zero_G_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_G_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_G_inner_scalar
.zero_G_row_done:
    leaq    (%rdi,%r15,8), %rdi       # advance by nl*8 (stride_G)
    decq    %rax
    jnz     .zero_G_outer
.after_zero_G:

    # Multiply E * F -> G
    # Registers:
    # %r12 = ni, %r13 = nj, %r15 = nl
    # %r8 = E base, %r11 = F base, %rdx = G base
    # %rax = j, %rcx = i, %rdx = l, %rsi = E_elem_ptr, %rdi = F_row, %r9 = G_row
    xorq    %rax, %rax                # j = 0
.loop_j3:
    cmpq    %r13, %rax
    jge     .end_loop_j3

    # E_elem_ptr = E + j*8
    leaq    (%r8,%rax,8), %rsi
    # F_row = F + j * (nl*8)
    imulq   %r15, %rax, %rbp
    leaq    (%r11,%rbp,8), %rdi
    # G_row = G base
    movq    %rdx, %r9

    xorq    %rcx, %rcx                # i = 0
.loop_i3:
    cmpq    %r12, %rcx
    jge     .end_loop_i3

    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized over l
    movq    %r15, %rbp                # nl
    shrq    $2, %rbp
    xorq    %rdx, %rdx
    testq   %rbp, %rbp
    jz      .scalar_loop_l3
.vec_loop_l3:
    vmovupd (%r9,%rdx,8), %ymm2
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_l3

.scalar_loop_l3:
    movq    %r15, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_l3
.scalar_body_l3:
    vmovsd  (%r9,%rdx,8), %xmm2
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_l3

.end_loop_l3:
    leaq    (%rsi,%r13,8), %rsi       # E_elem_ptr += nj*8 (stride_E)
    leaq    (%r9,%r15,8), %r9         # G_row += nl*8 (stride_G)
    incq    %rcx
    jmp     .loop_i3

.end_loop_i3:
    incq    %rax
    jmp     .loop_j3

.end_loop_j3:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
