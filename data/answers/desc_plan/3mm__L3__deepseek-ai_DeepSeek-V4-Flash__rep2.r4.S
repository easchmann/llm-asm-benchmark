    .text
    .globl  mm3

# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# stack: 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F_out, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save sizes in callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8, %rbx       # nm

    # Save E in a callee-saved register too
    movq    %r9, -8(%rbp)

    # ============ E = A * B ============
    movq    8(%rbp), %r11   # A
    movq    16(%rbp), %r10  # B
    movq    -8(%rbp), %r9   # E

    xorq    %r8, %r8        # i = 0
.L_E_i:
    cmpq    %r12, %r8
    jge     .L_E_done

    # Compute E row pointer: E + i*nj*8
    movq    %r8, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rdi   # rdi = E row

    xorq    %rsi, %rsi       # j = 0
.L_E_j:
    cmpq    %r13, %rsi
    jge     .L_E_jdone

    # If remaining j < 4, do scalar for this pair
    movq    %r13, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L_E_j_tail

    # Vectorized over j: process 4 columns at once
    vxorpd  %ymm0, %ymm0, %ymm0   # sum[0..3] = 0
    xorq    %rdx, %rdx             # k = 0
.L_E_k_vec:
    cmpq    %r14, %rdx
    jge     .L_E_k_vec_done

    # Load A[i][k] as scalar
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    vbroadcastsd (%r11,%rax), %ymm1   # broadcast a_ik

    # Load B[k][j..j+3] (contiguous in B row)
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovupd (%r10,%rax), %ymm2        # B[k][j..j+3]

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     .L_E_k_vec
.L_E_k_vec_done:
    # Store to E[i][j..j+3]
    vmovupd %ymm0, (%rdi,%rsi,8)

    addq    $4, %rsi
    jmp     .L_E_j

.L_E_j_tail:
    # Scalar computation for remaining j
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.L_E_k_tail:
    cmpq    %r14, %rdx
    jge     .L_E_k_tail_done

    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_E_k_tail
.L_E_k_tail_done:
    movsd   %xmm0, (%rdi,%rsi,8)
    incq    %rsi
    jmp     .L_E_j

.L_E_jdone:
    incq    %r8
    jmp     .L_E_i
.L_E_done:

    # ============ F = C * D ============
    movq    32(%rbp), %r11   # C
    movq    40(%rbp), %r10   # D
    movq    24(%rbp), %r9    # F_out

    xorq    %r8, %r8         # i = 0 (row index in C, up to nj)
.L_F_i:
    cmpq    %r13, %r8
    jge     .L_F_done

    # F row pointer: F + i*nl*8
    movq    %r8, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rdi   # rdi = F row

    xorq    %rsi, %rsi       # j = 0 (col of D, up to nl)
.L_F_j:
    cmpq    %r15, %rsi
    jge     .L_F_jdone

    # Tail check
    movq    %r15, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L_F_j_tail

    # Vectorized over j (nl dimension)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx       # k = 0 (nm)
.L_F_k_vec:
    cmpq    %rbx, %rdx
    jge     .L_F_k_vec_done

    # C[i][k] scalar
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    vbroadcastsd (%r11,%rax), %ymm1

    # D[k][j..j+3]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovupd (%r10,%rax), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     .L_F_k_vec
.L_F_k_vec_done:
    vmovupd %ymm0, (%rdi,%rsi,8)

    addq    $4, %rsi
    jmp     .L_F_j

.L_F_j_tail:
    # Scalar tail
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.L_F_k_tail:
    cmpq    %rbx, %rdx
    jge     .L_F_k_tail_done

    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_F_k_tail
.L_F_k_tail_done:
    movsd   %xmm0, (%rdi,%rsi,8)
    incq    %rsi
    jmp     .L_F_j

.L_F_jdone:
    incq    %r8
    jmp     .L_F_i
.L_F_done:

    # ============ G = E * F ============
    movq    -8(%rbp), %r11   # E
    movq    24(%rbp), %r10   # F_out
    movq    48(%rbp), %r9    # G

    xorq    %r8, %r8         # i = 0 (row of E, up to ni)
.L_G_i:
    cmpq    %r12, %r8
    jge     .L_G_done

    # G row pointer: G + i*nl*8
    movq    %r8, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rdi   # rdi = G row

    xorq    %rsi, %rsi       # l = 0 (column of G)
.L_G_l:
    cmpq    %r15, %rsi
    jge     .L_G_ldone

    # Tail check
    movq    %r15, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L_G_l_tail

    # Vectorized over l
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx       # j = 0 (inner over nj)
.L_G_j_vec:
    cmpq    %r13, %rdx
    jge     .L_G_j_vec_done

    # E[i][j] scalar
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    vbroadcastsd (%r11,%rax), %ymm1

    # F[j][l..l+3] (F row for fixed j)
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovupd (%r10,%rax), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rdx
    jmp     .L_G_j_vec
.L_G_j_vec_done:
    vmovupd %ymm0, (%rdi,%rsi,8)

    addq    $4, %rsi
    jmp     .L_G_l

.L_G_l_tail:
    # Scalar tail
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.L_G_j_tail:
    cmpq    %r13, %rdx
    jge     .L_G_j_tail_done

    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L_G_j_tail
.L_G_j_tail_done:
    movsd   %xmm0, (%rdi,%rsi,8)
    incq    %rsi
    jmp     .L_G_l

.L_G_ldone:
    incq    %r8
    jmp     .L_G_i
.L_G_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
