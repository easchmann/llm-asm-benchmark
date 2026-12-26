    .text
    .globl mm3
    .type mm3, @function

// void mm3(long ni, long nj, long nk, long nl, long nm,
//         double *E, const double *A, const double *B,
//         double *F, const double *C, const double *D, double *G)
//
// Registers:
//   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
//   r9 = E, stack: A, B, F, C, D, G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // alignment

    // Save pointers to stack (since we need many registers)
    movq    %r9, -8(%rbp)     // E
    movq    16(%rbp), %rax    // A
    movq    %rax, -16(%rbp)
    movq    24(%rbp), %rax    // B
    movq    %rax, -24(%rbp)
    movq    32(%rbp), %rax    // F
    movq    %rax, -32(%rbp)
    movq    40(%rbp), %rax    // C
    movq    %rax, -40(%rbp)
    movq    48(%rbp), %rax    // D
    movq    %rax, -48(%rbp)
    movq    56(%rbp), %rax    // G
    movq    %rax, -56(%rbp)

    // ============ Compute E = A*B (ni x nk) * (nk x nj) -> ni x nj ============
    movq    %rdi, %r15        // ni
    movq    %rsi, %r14        // nj
    movq    %rdx, %r13        // nk

    // E pointer
    movq    -8(%rbp), %r12    // E base

    // Loop i over rows of E
    xorl    %r10d, %r10d      // i = 0
.L_E_i_loop:
    cmpq    %r15, %r10
    jge     .L_E_done

    // Loop j over columns of E
    xorl    %r11d, %r11d      // j = 0
.L_E_j_loop:
    cmpq    %r14, %r11
    jge     .L_E_j_done

    // Compute dot product: sum_{k=0}^{nk-1} A[i* nk + k] * B[k* nj + j]
    // Use 4-wide AVX accumulation
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax        // k = 0

    // Precompute row/column offsets
    movq    %r10, %rbx
    imulq   %r13, %rbx        // rbx = i*nk
    movq    %r11, %rcx        // rcx = j

.L_E_k_loop:
    cmpq    %r13, %rax
    jge     .L_E_k_done

    // Load A[i*nk + k]  (scalar)
    movq    -16(%rbp), %rdx
    leaq    (%rbx,%rax,8), %rsi
    vmovsd  (%rdx,%rsi), %xmm1

    // Load B[k*nj + j]  (scalar)
    movq    -24(%rbp), %rdx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    vmovsd  (%rdx,%rdi,8), %xmm2

    // Multiply and accumulate into ymm0 (lower double)
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L_E_k_loop

.L_E_k_done:
    // Store result to E[i*nj + j]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    movq    -8(%rbp), %rdx
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %r11
    jmp     .L_E_j_loop

.L_E_j_done:
    incq    %r10
    jmp     .L_E_i_loop

.L_E_done:

    // ============ Compute F = C*D (nj x nm) * (nm x nl) -> nj x nl ============
    movq    %r14, %r15        // nj (rows of F)
    movq    %rcx, %r14        // nl (cols of F)
    movq    %r8, %r13         // nm (inner dim)

    // F pointer
    movq    -32(%rbp), %r12   // F base

    // Loop i over rows of F
    xorl    %r10d, %r10d      // i = 0
.L_F_i_loop:
    cmpq    %r15, %r10
    jge     .L_F_done

    // Loop j over columns of F
    xorl    %r11d, %r11d      // j = 0
.L_F_j_loop:
    cmpq    %r14, %r11
    jge     .L_F_j_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax        // k = 0

    // Precompute offsets
    movq    %r10, %rbx
    imulq   %r13, %rbx        // i*nm
    movq    %r11, %rcx        // j

.L_F_k_loop:
    cmpq    %r13, %rax
    jge     .L_F_k_done

    // Load C[i*nm + k]
    movq    -40(%rbp), %rdx
    leaq    (%rbx,%rax,8), %rsi
    vmovsd  (%rdx,%rsi), %xmm1

    // Load D[k*nl + j]
    movq    -48(%rbp), %rdx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    vmovsd  (%rdx,%rdi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L_F_k_loop

.L_F_k_done:
    // Store to F[i*nl + j]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    movq    -32(%rbp), %rdx
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %r11
    jmp     .L_F_j_loop

.L_F_j_done:
    incq    %r10
    jmp     .L_F_i_loop

.L_F_done:

    // ============ Compute G = E*F (ni x nj) * (nj x nl) -> ni x nl ============
    movq    %rdi, %r15        // ni (rows of G)
    movq    %r14, %r14        // nl (cols of G)  -- r14 already holds nl
    movq    %rsi, %r13        // nj (inner dim)

    // G pointer
    movq    -56(%rbp), %r12   // G base

    // Loop i over rows of G
    xorl    %r10d, %r10d      // i = 0
.L_G_i_loop:
    cmpq    %r15, %r10
    jge     .L_G_done

    // Loop j over columns of G
    xorl    %r11d, %r11d      // j = 0
.L_G_j_loop:
    cmpq    %r14, %r11
    jge     .L_G_j_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax        // k = 0

    // Precompute offsets
    movq    %r10, %rbx
    imulq   %r13, %rbx        // i*nj
    movq    %r11, %rcx        // j

.L_G_k_loop:
    cmpq    %r13, %rax
    jge     .L_G_k_done

    // Load E[i*nj + k]
    movq    -8(%rbp), %rdx
    leaq    (%rbx,%rax,8), %rsi
    vmovsd  (%rdx,%rsi), %xmm1

    // Load F[k*nl + j]
    movq    -32(%rbp), %rdx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    vmovsd  (%rdx,%rdi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L_G_k_loop

.L_G_k_done:
    // Store to G[i*nl + j]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    movq    -56(%rbp), %rdx
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %r11
    jmp     .L_G_j_loop

.L_G_j_done:
    incq    %r10
    jmp     .L_G_i_loop

.L_G_done:

    // Restore and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
