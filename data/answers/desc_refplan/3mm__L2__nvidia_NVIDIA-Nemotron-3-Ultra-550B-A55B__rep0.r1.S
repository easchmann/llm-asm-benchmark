.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* After pushes, stack layout (relative to %rsp):
     *  0: saved %rbx
     *  8: saved %rbp
     * 16: saved %r12
     * 24: saved %r13
     * 32: saved %r14
     * 40: saved %r15
     * 48: return address
     * 56: A (1st stack arg)
     * 64: B
     * 72: F
     * 80: C
     * 88: D
     * 96: G
     *
     * Registers on entry (System V):
     * %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
     */

    /* ================================================================
     * Product 1: E = A * B
     *   p = ni (%rdi), r = nk (%rdx), q = nj (%rsi)
     *   Y = A (56(%rsp)), Z = B (64(%rsp)), X = E (%r9)
     * ================================================================ */
    movq    64(%rsp), %r12        /* %r12 = B (Z base) */
    movq    56(%rsp), %r14        /* %r14 = A (Y base) */
    movq    %r9, %r13             /* %r13 = E (X base) */
    movq    %rsi, %r10            /* %r10 = q = nj */
    andq    $-4, %r10             /* %r10 = q & -4 */
    xorq    %rbx, %rbx            /* %rbx = i = 0 */

.Lrow_loop1:
    /* Zero row i of X */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax            /* %rax = j = 0 */
.Lzero_vec1:
    cmpq    %r10, %rax
    jge     .Lzero_scalar1
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec1
.Lzero_scalar1:
    cmpq    %rsi, %rax
    jge     .Lk_setup1
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar1

.Lk_setup1:
    xorq    %rbp, %rbp            /* %rbp = k = 0 */
    movq    %r12, %r15            /* %r15 = Z row pointer (starts at B) */

.Lk_loop1:
    cmpq    %rdx, %rbp
    jge     .Lnext_row1
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* broadcast A[i][k] */
    xorq    %rax, %rax            /* %rax = j = 0 */
.Lj_vec1:
    cmpq    %r10, %rax
    jge     .Lj_scalar1
    vmovupd (%r15,%rax,8), %ymm1          /* load Z[k][j:j+3] */
    vmulpd  %ymm0, %ymm1, %ymm2           /* ymm2 = broadcast * Z */
    vmovupd (%r13,%rax,8), %ymm1          /* load X[i][j:j+3] */
    vaddpd  %ymm2, %ymm1, %ymm1           /* ymm1 = X + ymm2 */
    vmovupd %ymm1, (%r13,%rax,8)          /* store */
    addq    $4, %rax
    jmp     .Lj_vec1
.Lj_scalar1:
    cmpq    %rsi, %rax
    jge     .Lnext_k1
    vmovsd  (%r15,%rax,8), %xmm2          /* load Z[k][j] */
    vmulsd  %xmm0, %xmm2, %xmm2           /* xmm2 = broadcast * Z */
    vmovsd  (%r13,%rax,8), %xmm1          /* load X[i][j] */
    vaddsd  %xmm2, %xmm1, %xmm1           /* xmm1 = X + xmm2 */
    vmovsd  %xmm1, (%r13,%rax,8)          /* store */
    incq    %rax
    jmp     .Lj_scalar1

.Lnext_k1:
    leaq    (%r15,%rsi,8), %r15   /* advance Z row by 8*q (q = nj) */
    incq    %rbp
    jmp     .Lk_loop1

.Lnext_row1:
    leaq    (%r13,%rsi,8), %r13   /* advance X row by 8*q */
    leaq    (%r14,%rdx,8), %r14   /* advance Y row by 8*r (r = nk) */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow_loop1

    /* ================================================================
     * Product 2: F = C * D
     *   p = nj (%rsi), r = nm (%r8), q = nl (%rcx)
     *   Y = C (80(%rsp)), Z = D (88(%rsp)), X = F (72(%rsp))
     * ================================================================ */
    movq    88(%rsp), %r12        /* %r12 = D (Z base) */
    movq    80(%rsp), %r14        /* %r14 = C (Y base) */
    movq    72(%rsp), %r13        /* %r13 = F (X base) */
    movq    %rcx, %r10            /* %r10 = q = nl */
    andq    $-4, %r10
    xorq    %rbx, %rbx            /* %rbx = i = 0 */

.Lrow_loop2:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_vec2:
    cmpq    %r10, %rax
    jge     .Lzero_scalar2
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec2
.Lzero_scalar2:
    cmpq    %rcx, %rax
    jge     .Lk_setup2
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar2

.Lk_setup2:
    xorq    %rbp, %rbp
    movq    %r12, %r15

.Lk_loop2:
    cmpq    %r8, %rbp
    jge     .Lnext_row2
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.Lj_vec2:
    cmpq    %r10, %rax
    jge     .Lj_scalar2
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec2
.Lj_scalar2:
    cmpq    %rcx, %rax
    jge     .Lnext_k2
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_scalar2

.Lnext_k2:
    leaq    (%r15,%rcx,8), %r15   /* advance Z row by 8*q (q = nl) */
    incq    %rbp
    jmp     .Lk_loop2

.Lnext_row2:
    leaq    (%r13,%rcx,8), %r13   /* advance X row by 8*q */
    leaq    (%r14,%r8,8), %r14    /* advance Y row by 8*r (r = nm) */
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lrow_loop2

    /* ================================================================
     * Product 3: G = E * F
     *   p = ni (%rdi), r = nj (%rsi), q = nl (%rcx)
     *   Y = E (%r9), Z = F (72(%rsp)), X = G (96(%rsp))
     * ================================================================ */
    movq    72(%rsp), %r12        /* %r12 = F (Z base) */
    movq    %r9, %r14             /* %r14 = E (Y base) */
    movq    96(%rsp), %r13        /* %r13 = G (X base) */
    movq    %rcx, %r10            /* %r10 = q = nl */
    andq    $-4, %r10
    xorq    %rbx, %rbx            /* %rbx = i = 0 */

.Lrow_loop3:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_vec3:
    cmpq    %r10, %rax
    jge     .Lzero_scalar3
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec3
.Lzero_scalar3:
    cmpq    %rcx, %rax
    jge     .Lk_setup3
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar3

.Lk_setup3:
    xorq    %rbp, %rbp
    movq    %r12, %r15

.Lk_loop3:
    cmpq    %rsi, %rbp
    jge     .Lnext_row3
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.Lj_vec3:
    cmpq    %r10, %rax
    jge     .Lj_scalar3
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec3
.Lj_scalar3:
    cmpq    %rcx, %rax
    jge     .Lnext_k3
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_scalar3

.Lnext_k3:
    leaq    (%r15,%rcx,8), %r15   /* advance Z row by 8*q (q = nl) */
    incq    %rbp
    jmp     .Lk_loop3

.Lnext_row3:
    leaq    (%r13,%rcx,8), %r13   /* advance X row by 8*q */
    leaq    (%r14,%rsi,8), %r14   /* advance Y row by 8*r (r = nj) */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow_loop3

    /* Clean up */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
