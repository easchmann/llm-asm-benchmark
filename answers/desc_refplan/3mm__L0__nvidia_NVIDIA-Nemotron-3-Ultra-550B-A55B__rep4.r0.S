.global mm3
mm3:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments in registers (preserved throughout):
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    // Stack arguments (after pushes, offsets from %rsp):
    // 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    // ================================================================
    // 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    //    p = ni (rdi), r = nk (rdx), q = nj (rsi)
    //    X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
    // ================================================================
    movq    56(%rsp), %r14          // Y_base = A
    movq    64(%rsp), %r12          // Z_base = B
    movq    %r9, %r13               // X_base = E
    movq    %rsi, %r10              // q = nj
    andq    $-4, %r10               // r10 = q & -4

    xorq    %rbx, %rbx              // i = 0
.L_i_loop1:
    // Zero row i of X (E)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              // j = 0
.L_zero_vec1:
    cmpq    %r10, %rax
    jge     .L_zero_scalar1
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rsi, %rax              // q = nj
    jge     .L_zero_done1
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_scalar1
.L_zero_done1:

    movq    %r12, %r15              // r15 = Z_base (start of Z for this i)
    xorq    %rbp, %rbp              // k = 0
.L_k_loop1:
    // Broadcast Y[i][k]
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax              // j = 0
.L_j_vec_loop1:
    cmpq    %r10, %rax
    jge     .L_j_scalar_loop1

    vmovupd (%r15,%rax,8), %ymm1    // Z[k][j:j+3]
    vmovupd (%r13,%rax,8), %ymm2    // X[i][j:j+3]
    vmulpd  %ymm1, %ymm0, %ymm1     // ymm1 = Z * Y_ik
    vaddpd  %ymm1, %ymm2, %ymm2     // ymm2 += ymm1
    vmovupd %ymm2, (%r13,%rax,8)    // store X[i][j:j+3]

    addq    $4, %rax
    jmp     .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq    %rsi, %rax              // q = nj
    jge     .L_j_done1

    vmovsd  (%r15,%rax,8), %xmm1    // Z[k][j]
    vmovsd  (%r13,%rax,8), %xmm2    // X[i][j]
    vmulsd  %xmm1, %xmm0, %xmm1     // xmm1 = Z * Y_ik
    vaddsd  %xmm1, %xmm2, %xmm2     // xmm2 += xmm1
    vmovsd  %xmm2, (%r13,%rax,8)    // store X[i][j]

    incq    %rax
    jmp     .L_j_scalar_loop1

.L_j_done1:
    // Advance r15 to next row of Z: r15 += 8*q (q = nj = rsi)
    leaq    (%r15,%rsi,8), %r15

    incq    %rbp
    cmpq    %rdx, %rbp              // r = nk
    jl      .L_k_loop1

    // Advance r13 to next row of X: r13 += 8*q
    leaq    (%r13,%rsi,8), %r13
    // Advance r14 to next row of Y: r14 += 8*r (r = nk = rdx)
    leaq    (%r14,%rdx,8), %r14

    incq    %rbx
    cmpq    %rdi, %rbx              // p = ni
    jl      .L_i_loop1

    // ================================================================
    // 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    //    p = nj (rsi), r = nm (r8), q = nl (rcx)
    //    X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
    // ================================================================
    movq    72(%rsp), %r13          // X_base = F
    movq    80(%rsp), %r14          // Y_base = C
    movq    88(%rsp), %r12          // Z_base = D
    movq    %rcx, %r10              // q = nl
    andq    $-4, %r10               // r10 = q & -4

    xorq    %rbx, %rbx              // i = 0
.L_i_loop2:
    // Zero row i of X (F)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec2:
    cmpq    %r10, %rax
    jge     .L_zero_scalar2
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec2
.L_zero_scalar2:
    cmpq    %rcx, %rax              // q = nl
    jge     .L_zero_done2
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_scalar2
.L_zero_done2:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L_k_loop2:
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax
.L_j_vec_loop2:
    cmpq    %r10, %rax
    jge     .L_j_scalar_loop2

    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L_j_vec_loop2

.L_j_scalar_loop2:
    cmpq    %rcx, %rax              // q = nl
    jge     .L_j_done2

    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .L_j_scalar_loop2

.L_j_done2:
    // r15 += 8*q (q = nl = rcx)
    leaq    (%r15,%rcx,8), %r15

    incq    %rbp
    cmpq    %r8, %rbp               // r = nm
    jl      .L_k_loop2

    // r13 += 8*q
    leaq    (%r13,%rcx,8), %r13
    // r14 += 8*r (r = nm = r8)
    leaq    (%r14,%r8,8), %r14

    incq    %rbx
    cmpq    %rsi, %rbx              // p = nj
    jl      .L_i_loop2

    // ================================================================
    // 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    //    p = ni (rdi), r = nj (rsi), q = nl (rcx)
    //    X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
    // ================================================================
    movq    96(%rsp), %r13          // X_base = G
    movq    %r9, %r14               // Y_base = E
    movq    72(%rsp), %r12          // Z_base = F
    movq    %rcx, %r10              // q = nl
    andq    $-4, %r10               // r10 = q & -4

    xorq    %rbx, %rbx              // i = 0
.L_i_loop3:
    // Zero row i of X (G)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L_zero_vec3:
    cmpq    %r10, %rax
    jge     .L_zero_scalar3
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec3
.L_zero_scalar3:
    cmpq    %rcx, %rax              // q = nl
    jge     .L_zero_done3
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_zero_scalar3
.L_zero_done3:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L_k_loop3:
    vmovsd  (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax
.L_j_vec_loop3:
    cmpq    %r10, %rax
    jge     .L_j_scalar_loop3

    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L_j_vec_loop3

.L_j_scalar_loop3:
    cmpq    %rcx, %rax              // q = nl
    jge     .L_j_done3

    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .L_j_scalar_loop3

.L_j_done3:
    // r15 += 8*q (q = nl = rcx)
    leaq    (%r15,%rcx,8), %r15

    incq    %rbp
    cmpq    %rsi, %rbp              // r = nj
    jl      .L_k_loop3

    // r13 += 8*q
    leaq    (%r13,%rcx,8), %r13
    // r14 += 8*r (r = nj = rsi)
    leaq    (%r14,%rsi,8), %r14

    incq    %rbx
    cmpq    %rdi, %rbx              // p = ni
    jl      .L_i_loop3

    // Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
