.text
.globl mm3
.type mm3, @function
.section .bss
.Lzero:
    .double 0.0
.text

mm3:
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbp
    pushq %rbx

    /* 
     * Arguments on entry (System V):
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
     * [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
     *
     * After 6 pushes (48 bytes), the arguments are at:
     * [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G
     */

    /* Save arguments to stack for later use */
    movq %rdi,  8(%rsp)    /* ni  */
    movq %rsi, 16(%rsp)    /* nj  */
    movq %rdx, 24(%rsp)    /* nk  */
    movq %rcx, 32(%rsp)    /* nl  */
    movq %r8,  40(%rsp)    /* nm  */
    movq %r9,  48(%rsp)    /* E   */
    movq 56(%rsp), 56(%rsp) /* A (already there) */
    movq 64(%rsp), 64(%rsp) /* B (already there) */
    movq 72(%rsp), 72(%rsp) /* F (already there) */
    movq 80(%rsp), 80(%rsp) /* C (already there) */
    movq 88(%rsp), 88(%rsp) /* D (already there) */
    movq 96(%rsp), 96(%rsp) /* G (already there) */

    /*
     * Product helper: X(p,q) = Y(p,r) * Z(r,q)
     * X, Y, Z are row-major matrices.
     *
     * For each product, we do:
     *   for i in 0..p-1:
     *     zero X[i][0..q-1]
     *     Y_row = &Y[i][0]
     *     Z_row = &Z[0][0]
     *     for k in 0..r-1:
     *       val = Y_row[k]
     *       broadcast val to ymm
     *       X[i][0..q-1] += val * Z[k][0..q-1]
     *       Y_row += 8
     *       Z_row += q*8
     */

    /* ===== Product 1: E = A * B ===== */
    /* E(ni,nj) = A(ni,nk) * B(nk,nj) */
    /* p=ni, r=nk, q=nj */
    movq 8(%rsp),  %r10    /* p = ni */
    movq 24(%rsp), %r11    /* r = nk */
    movq 16(%rsp), %r12    /* q = nj */
    movq 48(%rsp), %r13    /* X = E */
    movq 56(%rsp), %r14    /* Y = A */
    movq 64(%rsp), %r15    /* Z = B */

    xorq %rbx, %rbx        /* i = 0 */
    jmp .Lp1_i

.Lp1_i:
    /* Zero X[i][0..q-1] */
    leaq (%r13,%rbx,%r12,8), %rax   /* &X[i][0] */
    movq %r12, %rcx                 /* count = q */
    testq %rcx, %rcx
    jz .Lp1_zero_done
.Lp1_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp1_zero
.Lp1_zero_done:

    /* Inner loop over k */
    movq %r11, %rcx         /* k count = r */
    testq %rcx, %rcx
    jz .Lp1_i_next

    leaq (%r14,%rbx,%r11,8), %rax   /* &Y[i][0] */
    movq %r15, %rbp                 /* &Z[0][0] */
    leaq (%r13,%rbx,%r12,8), %rdx   /* &X[i][0] */

.Lp1_k:
    /* Load Y[i][k], broadcast to ymm0 */
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vector part: process 4 doubles at a time */
    movq %r12, %r8
    andq $-4, %r8                    /* r8 = q & -4 */
    testq %r8, %r8
    jz .Lp1_k_scalar_only

    xorl %r9d, %r9d                 /* j = 0 */
.Lp1_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp1_k_vec

    /* Scalar tail */
    movq %r8, %rdi                   /* start scalar index */
    movq %r12, %rax
    subq %r8, %rax                   /* scalar count */
    testq %rax, %rax
    jz .Lp1_k_next

.Lp1_k_scalar:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp1_k_scalar
.Lp1_k_scalar_only:

.Lp1_k_next:
    /* Advance pointers */
    addq $8, %rax                    /* Y_row += 1 element */
    leaq (%rbp,%r12,8), %rbp        /* Z_row += q elements */
    subq $1, %rcx
    jnz .Lp1_k

.Lp1_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp1_i

    /* ===== Product 2: F = C * D ===== */
    /* F(nj,nl) = C(nj,nm) * D(nm,nl) */
    /* p=nj, r=nm, q=nl */
    movq 16(%rsp), %r10    /* p = nj */
    movq 40(%rsp), %r11    /* r = nm */
    movq 32(%rsp), %r12    /* q = nl */
    movq 72(%rsp), %r13    /* X = F */
    movq 80(%rsp), %r14    /* Y = C */
    movq 88(%rsp), %r15    /* Z = D */

    xorq %rbx, %rbx
    jmp .Lp2_i

.Lp2_i:
    /* Zero X[i][0..q-1] */
    leaq (%r13,%rbx,%r12,8), %rax
    movq %r12, %rcx
    testq %rcx, %rcx
    jz .Lp2_zero_done
.Lp2_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp2_zero
.Lp2_zero_done:

    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lp2_i_next

    leaq (%r14,%rbx,%r11,8), %rax
    movq %r15, %rbp
    leaq (%r13,%rbx,%r12,8), %rdx

.Lp2_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r12, %r8
    andq $-4, %r8
    testq %r8, %r8
    jz .Lp2_k_scalar_only

    xorl %r9d, %r9d
.Lp2_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp2_k_vec

    movq %r8, %rdi
    movq %r12, %rax
    subq %r8, %rax
    testq %rax, %rax
    jz .Lp2_k_next

.Lp2_k_scalar:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp2_k_scalar
.Lp2_k_scalar_only:

.Lp2_k_next:
    addq $8, %rax
    leaq (%rbp,%r12,8), %rbp
    subq $1, %rcx
    jnz .Lp2_k

.Lp2_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp2_i

    /* ===== Product 3: G = E * F ===== */
    /* G(ni,nl) = E(ni,nj) * F(nj,nl) */
    /* p=ni, r=nj, q=nl */
    movq 8(%rsp),  %r10    /* p = ni */
    movq 16(%rsp), %r11    /* r = nj */
    movq 32(%rsp), %r12    /* q = nl */
    movq 96(%rsp), %r13    /* X = G */
    movq 48(%rsp), %r14    /* Y = E */
    movq 72(%rsp), %r15    /* Z = F */

    xorq %rbx, %rbx
    jmp .Lp3_i

.Lp3_i:
    /* Zero X[i][0..q-1] */
    leaq (%r13,%rbx,%r12,8), %rax
    movq %r12, %rcx
    testq %rcx, %rcx
    jz .Lp3_zero_done
.Lp3_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp3_zero
.Lp3_zero_done:

    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lp3_i_next

    leaq (%r14,%rbx,%r11,8), %rax
    movq %r15, %rbp
    leaq (%r13,%rbx,%r12,8), %rdx

.Lp3_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r12, %r8
    andq $-4, %r8
    testq %r8, %r8
    jz .Lp3_k_scalar_only

    xorl %r9d, %r9d
.Lp3_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp3_k_vec

    movq %r8, %rdi
    movq %r12, %rax
    subq %r8, %rax
    testq %rax, %rax
    jz .Lp3_k_next

.Lp3_k_scalar:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp3_k_scalar
.Lp3_k_scalar_only:

.Lp3_k_next:
    addq $8, %rax
    leaq (%rbp,%r12,8), %rbp
    subq $1, %rcx
    jnz .Lp3_k

.Lp3_i_next:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp3_i

    vzeroupper
    popq %rbx
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

.size mm3, .-mm3
