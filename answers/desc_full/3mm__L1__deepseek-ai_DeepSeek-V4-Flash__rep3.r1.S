    .text
    .globl mm3
    .type mm3, @function

// void mm3(long ni, long nj, long nk, long nl, long nm,
//         double *E, const double *A, const double *B,
//         double *F, const double *C, const double *D, double *G)
//
// SysV: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
// stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp          // align to 16 and room for locals

    // Save original parameters that we need later
    movq    %rdi, -8(%rbp)     // ni
    movq    %rsi, -16(%rbp)    // nj
    movq    %rdx, -24(%rbp)    // nk
    movq    %rcx, -32(%rbp)    // nl
    movq    %r8, -40(%rbp)     // nm
    movq    %r9, -48(%rbp)     // E
    movq    16(%rbp), %rax     // A
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax     // B
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax     // F
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax     // C
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax     // D
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax     // G
    movq    %rax, -96(%rbp)

    // ============ Compute E = A*B ============
    movq    -8(%rbp), %r15     // ni
    movq    -16(%rbp), %r14    // nj
    movq    -24(%rbp), %r13    // nk
    movq    -48(%rbp), %r12    // E base

    xorl    %ebx, %ebx         // i = 0
.L_E_i:
    cmpq    %r15, %rbx
    jge     .L_E_done

    xorl    %r10d, %r10d       // j = 0
.L_E_j:
    cmpq    %r14, %r10
    jge     .L_E_j_done

    // dot product
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax         // k = 0

    // r11 = i*nk (fixed for this row)
    movq    %rbx, %r11
    imulq   %r13, %r11
    // rsi = j (fixed for this column)
    movq    %r10, %rsi

.L_E_k:
    cmpq    %r13, %rax
    jge     .L_E_k_done

    // Load A[i*nk + k]
    movq    -56(%rbp), %rcx
    leaq    (%r11,%rax,8), %rdx
    vmovsd  (%rcx,%rdx), %xmm1

    // Load B[k*nj + j]
    movq    -64(%rbp), %rcx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rcx,%rdi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L_E_k

.L_E_k_done:
    // Store E[i*nj + j]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  %xmm0, (%r12,%rax,8)

    incq    %r10
    jmp     .L_E_j

.L_E_j_done:
    incq    %rbx
    jmp     .L_E_i

.L_E_done:

    // ============ Compute F = C*D ============
    movq    -16(%rbp), %r15    // nj (rows of F)
    movq    -32(%rbp), %r14    // nl (cols of F)
    movq    -40(%rbp), %r13    // nm (inner dim)
    movq    -72(%rbp), %r12    // F base

    xorl    %ebx, %ebx         // i = 0
.L_F_i:
    cmpq    %r15, %rbx
    jge     .L_F_done

    xorl    %r10d, %r10d       // j = 0
.L_F_j:
    cmpq    %r14, %r10
    jge     .L_F_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax         // k = 0

    movq    %rbx, %r11
    imulq   %r13, %r11         // i*nm
    movq    %r10, %rsi         // j

.L_F_k:
    cmpq    %r13, %rax
    jge     .L_F_k_done

    // Load C[i*nm + k]
    movq    -80(%rbp), %rcx
    leaq    (%r11,%rax,8), %rdx
    vmovsd  (%rcx,%rdx), %xmm1

    // Load D[k*nl + j]
    movq    -88(%rbp), %rcx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rcx,%rdi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L_F_k

.L_F_k_done:
    // Store F[i*nl + j]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  %xmm0, (%r12,%rax,8)

    incq    %r10
    jmp     .L_F_j

.L_F_j_done:
    incq    %rbx
    jmp     .L_F_i

.L_F_done:

    // ============ Compute G = E*F ============
    movq    -8(%rbp), %r15     // ni (rows of G)
    movq    -32(%rbp), %r14    // nl (cols of G)
    movq    -16(%rbp), %r13    // nj (inner dim)
    movq    -96(%rbp), %r12    // G base

    xorl    %ebx, %ebx         // i = 0
.L_G_i:
    cmpq    %r15, %rbx
    jge     .L_G_done

    xorl    %r10d, %r10d       // j = 0
.L_G_j:
    cmpq    %r14, %r10
    jge     .L_G_j_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax         // k = 0

    movq    %rbx, %r11
    imulq   %r13, %r11         // i*nj
    movq    %r10, %rsi         // j

.L_G_k:
    cmpq    %r13, %rax
    jge     .L_G_k_done

    // Load E[i*nj + k]
    movq    -48(%rbp), %rcx
    leaq    (%r11,%rax,8), %rdx
    vmovsd  (%rcx,%rdx), %xmm1

    // Load F[k*nl + j]
    movq    -72(%rbp), %rcx
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rcx,%rdi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L_G_k

.L_G_k_done:
    // Store G[i*nl + j]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    vmovsd  %xmm0, (%r12,%rax,8)

    incq    %r10
    jmp     .L_G_j

.L_G_j_done:
    incq    %rbx
    jmp     .L_G_i

.L_G_done:

    // Restore and return
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
