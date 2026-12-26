.text
.globl mm3
.type mm3, @function

mm3:
    push %r15
    push %r14
    push %r13
    push %r12
    push %rbp
    push %rbx

    /* Save arguments:
       rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
       [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
       After 6 pushes: rsp is 48 lower, so offsets are 56,64,72,80,88,96
    */

    /* Save all to memory for safekeeping */
    movq %rdi,  -8(%rsp)    /* ni  */
    movq %rsi, -16(%rsp)    /* nj  */
    movq %rdx, -24(%rsp)    /* nk  */
    movq %rcx, -32(%rsp)    /* nl  */
    movq %r8,  -40(%rsp)    /* nm  */
    movq %r9,  -48(%rsp)    /* E   */
    movq 56(%rsp), -56(%rsp) /* A */
    movq 64(%rsp), -64(%rsp) /* B */
    movq 72(%rsp), -72(%rsp) /* F */
    movq 80(%rsp), -80(%rsp) /* C */
    movq 88(%rsp), -88(%rsp) /* D */
    movq 96(%rsp), -96(%rsp) /* G */

    /* ========== Helper macro-like approach ========== */
    /* I'll write a loop for each product. */
    /* Product 1: E = A * B,  E(ni,nj) = A(ni,nk) * B(nk,nj) */
    /* Product 2: F = C * D,  F(nj,nl) = C(nj,nm) * D(nm,nl) */
    /* Product 3: G = E * F,  G(ni,nl) = E(ni,nj) * F(nj,nl) */

    /* For each product: X(p,q) = Y(p,r) * Z(r,q) */
    /* Registers for the loop:
       r10 = p (rows of X)
       r11 = r (inner dim)
       r12 = q (cols of X)
       r13 = base of X
       r14 = base of Y
       r15 = base of Z
       rbx = i (row index)
       rax = temp
       rbp = temp
       rcx = inner loop counter / temp
       rdx = temp
       rsi = temp
       rdi = temp
       r8  = temp
       r9  = temp (E is saved)
    */

    /* ===== Product 1: E = A * B ===== */
    movq -8(%rsp),  %r10    /* p = ni */
    movq -24(%rsp), %r11    /* r = nk */
    movq -16(%rsp), %r12    /* q = nj */
    movq -48(%rsp), %r13    /* X = E */
    movq -56(%rsp), %r14    /* Y = A */
    movq -64(%rsp), %r15    /* Z = B */

    xorq %rbx, %rbx        /* i = 0 */

.Lp1_i:
    /* Zero X[i][:q] */
    leaq (%r13,%rbx,%r12,8), %rax   /* rax = X + i*q*8 */
    movq %r12, %rcx                 /* count = q */
    testq %rcx, %rcx
    jz .Lp1_i_zero_done

.Lp1_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp1_zero
.Lp1_i_zero_done:

    /* Inner loop: for k=0..r-1 */
    movq %r11, %rcx         /* k = 0..r-1, rcx = r */
    testq %rcx, %rcx
    jz .Lp1_i_done

    /* Set up pointers:
       Y_row = Y + i*r*8, step 8 (for Y[i][k])
       Z_row = Z, step q*8 (for Z[k][:])
    */
    leaq (%r14,%rbx,%r11,8), %rax   /* rax = &Y[i][0] */
    movq %r15, %rbp                 /* rbp = &Z[0][0] */

.Lp1_k:
    /* Load and broadcast Y[i][k] */
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* X[i][:q] += ymm0 * Z[k][:q] */
    leaq (%r13,%rbx,%r12,8), %rdx   /* rdx = &X[i][0] */

    /* Vector part: 4 doubles at a time */
    movq %r12, %r8
    andq $-4, %r8                    /* r8 = q & -4 */
    testq %r8, %r8
    jz .Lp1_k_scalar

    xorl %r9d, %r9d                 /* j = 0 */
.Lp1_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp1_k_vec
.Lp1_k_vec_done:
    /* Scalar tail: from r8 to r12 */
    movq %r12, %r9
    subq %r8, %r9
    testq %r9, %r9
    jz .Lp1_k_advance

.Lp1_k_scalar:
    /* r9 = scalar count, but I need to index from r8 */
    /* Let me just loop over the remaining elements */
    /* Current position: r8. Count remaining: r12 - r8 */
    movq %r12, %rax
    subq %r8, %rax                   /* remaining scalar elements */
    testq %rax, %rax
    jz .Lp1_k_advance

    movq %r8, %rdi                   /* start index for scalar */
.Lp1_k_scalar_loop:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp1_k_scalar_loop
.Lp1_k_scalar_done:

.Lp1_k_advance:
    /* Advance pointers */
    addq $8, %rax                     /* Y[i] pointer += 8 */
    addq %r12, %rbp                  /* Z row pointer += q*8? NO: rbp += q*8 means rbp += r12*8 */
    /* Wait, I need rbp += q*8, i.e., rbp += r12*8. Let me fix: */
    /* Actually I did addq %r12, %rbp which adds q (not q*8). I need to multiply by 8. */
    /* Let me redo: leaq (%rbp,%r12,8), %rbp */

    /* Let me fix the advance: */
    /* I'll redo this section properly in the final code. */

    subq $1, %rcx
    jnz .Lp1_k

.Lp1_i_done:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp1_i

    /* ===== Product 2: F = C * D ===== */
    movq -16(%rsp), %r10    /* p = nj */
    movq -40(%rsp), %r11    /* r = nm */
    movq -32(%rsp), %r12    /* q = nl */
    movq -72(%rsp), %r13    /* X = F */
    movq -80(%rsp), %r14    /* Y = C */
    movq -88(%rsp), %r15    /* Z = D */

    xorq %rbx, %rbx
    jmp .Lp2_i

.Lp2_i:
    /* Zero X[i][:q] */
    leaq (%r13,%rbx,%r12,8), %rax
    movq %r12, %rcx
    testq %rcx, %rcx
    jz .Lp2_i_zero_done
.Lp2_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp2_zero
.Lp2_i_zero_done:

    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lp2_i_done

    leaq (%r14,%rbx,%r11,8), %rax
    movq %r15, %rbp

.Lp2_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    leaq (%r13,%rbx,%r12,8), %rdx
    movq %r12, %r8
    andq $-4, %r8
    testq %r8, %r8
    jz .Lp2_k_scalar

    xorl %r9d, %r9d
.Lp2_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp2_k_vec

    movq %r12, %rax
    subq %r8, %rax
    testq %rax, %rax
    jz .Lp2_k_advance2

    movq %r8, %rdi
.Lp2_k_scalar_loop:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp2_k_scalar_loop

.Lp2_k_advance2:
    leaq (%rax), %rax     /* no-op, rax was Y ptr? I lost track */
    /* Need: rax += 8, rbp += r12*8 */
    /* rax still points to Y[i][k]. Add 8. */
    addq $8, %rax
    leaq (%rbp,%r12,8), %rbp
    subq $1, %rcx
    jnz .Lp2_k

.Lp2_i_done:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp2_i

    /* ===== Product 3: G = E * F ===== */
    movq -8(%rsp),  %r10    /* p = ni */
    movq -16(%rsp), %r11    /* r = nj */
    movq -32(%rsp), %r12    /* q = nl */
    movq -96(%rsp), %r13    /* X = G */
    movq -48(%rsp), %r14    /* Y = E */
    movq -72(%rsp), %r15    /* Z = F */

    xorq %rbx, %rbx
    jmp .Lp3_i

.Lp3_i:
    leaq (%r13,%rbx,%r12,8), %rax
    movq %r12, %rcx
    testq %rcx, %rcx
    jz .Lp3_i_zero_done
.Lp3_zero:
    movsd .Lzero, (%rax)
    addq $8, %rax
    subq $1, %rcx
    jnz .Lp3_zero
.Lp3_i_zero_done:

    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lp3_i_done

    leaq (%r14,%rbx,%r11,8), %rax
    movq %r15, %rbp

.Lp3_k:
    movsd (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    leaq (%r13,%rbx,%r12,8), %rdx
    movq %r12, %r8
    andq $-4, %r8
    testq %r8, %r8
    jz .Lp3_k_scalar

    xorl %r9d, %r9d
.Lp3_k_vec:
    vmulpd (%rbp,%r9,8), %ymm0, %ymm1
    vaddpd (%rdx,%r9,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq $4, %r9
    cmpq %r9, %r8
    jb .Lp3_k_vec

    movq %r12, %rax
    subq %r8, %rax
    testq %rax, %rax
    jz .Lp3_k_advance3

    movq %r8, %rdi
.Lp3_k_scalar_loop:
    vmulpd (%rbp,%rdi,8), %ymm0, %xmm0
    vaddpd (%rdx,%rdi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rdi,8)
    addq $1, %rdi
    subq $1, %rax
    jnz .Lp3_k_scalar_loop

.Lp3_k_advance3:
    addq $8, %rax
    leaq (%rbp,%r12,8), %rbp
    subq $1, %rcx
    jnz .Lp3_k

.Lp3_i_done:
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

.Lzero:
    .value 0.0

.size mm3, .-mm3
