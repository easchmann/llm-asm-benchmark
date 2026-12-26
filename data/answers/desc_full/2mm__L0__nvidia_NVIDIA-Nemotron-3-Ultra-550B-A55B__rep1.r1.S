.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load integer/pointer arguments (System V AMD64 ABI) */
    movq    %rdi, %rbx        /* ni */
    movq    %rsi, %rbp        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* nl */
    movq    %r8,  %r14        /* tmp */
    movq    %r9,  %r15        /* A */

    /* Stack arguments: B (8), C (16), D (24) from original RSP.
       After 6 pushes, RSP = original_RSP - 48.
       Offsets: B @ 56, C @ 64, D @ 72 */
    movq    56(%rsp), %r10    /* B */
    movq    64(%rsp), %r11    /* C */
    movq    72(%rsp), %r8     /* D */

    /* alpha in %xmm0, beta in %xmm1 */
    vbroadcastsd %xmm1, %ymm1 /* ymm1 = beta broadcast */
    /* alpha remains in %xmm0 (scalar) */

    /* ============================================================
     * First loop: tmp = alpha * A * B
     * tmp is ni x nj, A is ni x nk, B is nk x nj (row-major)
     * Loop order: i (outer), k (middle), j (inner vectorized)
     * ============================================================ */
    leaq    (%rbp,%rbp,8), %r9          /* r9 = nj * 8 (nj8) */

    movq    %r14, %rsi                  /* tmp_row = tmp_base */
    movq    %r15, %rdi                  /* A_row   = A_base  */

    movq    %rbx, %rax                  /* i counter = ni */
    testq   %rax, %rax
    je      .Lfirst_loop_done

.Li_loop1:
    /* Zero current tmp row (nj elements) */
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rsi, %rdx                  /* pointer for zeroing */
    movq    %rbp, %rcx
    shrq    $2, %rcx                    /* nj / 4 */
    je      .Lzero_rem1
.Lzero_vec1:
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jne     .Lzero_vec1
.Lzero_rem1:
    movq    %rbp, %rcx
    andq    $3, %rcx                    /* nj % 4 */
    je      .Lzero_done1
    xorl    %r8d, %r8d
.Lscalar_zero1:
    vmovsd  %xmm2, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rcx, %r8
    jne     .Lscalar_zero1
.Lzero_done1:

    /* k loop */
    movq    %r12, %rcx                  /* k counter = nk */
    movq    %r10, %rdx                  /* B_row = B_base */
.Lk_loop1:
    /* a = alpha * A[i*nk + k] */
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3         /* xmm0 = alpha */
    vbroadcastsd %xmm3, %ymm3           /* ymm3 = a broadcast */

    /* j vector loop */
    movq    %rbp, %r8
    shrq    $2, %r8                     /* nj / 4 */
    je      .Lj_rem1
    movq    %rsi, %r15                  /* running tmp_ptr = tmp_row */
    movq    %rdx, %r11                  /* running B_ptr = B_row   */
.Lj_vec_loop1:
    vmovupd (%r11), %ymm4               /* load 4 B elements */
    vmovupd (%r15), %ymm5               /* load 4 tmp elements */
    vfmadd231pd %ymm3, %ymm4, %ymm5     /* tmp = tmp + a * B */
    vmovupd %ymm5, (%r15)
    addq    $32, %r15
    addq    $32, %r11
    decq    %r8
    jne     .Lj_vec_loop1
.Lj_rem1:
    movq    %rbp, %r8
    andq    $3, %r8                     /* nj % 4 */
    je      .Lj_done1
    /* Use running pointers %r11 (B) and %r15 (tmp) which already point to remainder start */
.Lscalar_j1:
    vmovsd  (%r11), %xmm4
    vmovsd  (%r15), %xmm5
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15)
    addq    $8, %r11
    addq    $8, %r15
    decq    %r8
    jne     .Lscalar_j1
.Lj_done1:

    /* Advance to next k */
    addq    $8, %rdi                    /* A_row += 8 */
    addq    %r9, %rdx                   /* B_row += nj8 */
    decq    %rcx
    jne     .Lk_loop1

    /* Next i */
    addq    %r9, %rsi                   /* tmp_row += nj8 */
    /* A_row already points to next row (advanced nk times) */
    decq    %rax
    jne     .Li_loop1

.Lfirst_loop_done:

    /* Reload C and D bases (overwritten in first loop) */
    movq    64(%rsp), %r11              /* C_base */
    movq    72(%rsp), %r8               /* D_base */

    /* ============================================================
     * Second loop: D = beta*D + tmp*C
     * D is ni x nl, tmp is ni x nj, C is nj x nl
     * Loop order: i (outer), k (middle), j (inner vectorized)
     * ============================================================ */
    movq    %r8, %rsi                   /* D_row = D_base */
    movq    %r14, %rdi                  /* tmp_row = tmp_base */

    movq    %rbx, %rax                  /* i counter = ni */
    testq   %rax, %rax
    je      .Lsecond_loop_done

.Li_loop2:
    leaq    (%r13,%r13,8), %r9          /* r9 = nl * 8 (nl8) */

    /* Scale D_row by beta */
    movq    %rsi, %rdx
    movq    %r13, %rcx
    shrq    $2, %rcx                    /* nl / 4 */
    je      .Lscale_rem2
.Lscale_vec2:
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jne     .Lscale_vec2
.Lscale_rem2:
    movq    %r13, %rcx
    andq    $3, %rcx                    /* nl % 4 */
    je      .Lscale_done2
    xorl    %r10d, %r10d
.Lscalar_scale2:
    vmovsd  (%rdx,%r10,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r10,8)
    incq    %r10
    cmpq    %rcx, %r10
    jne     .Lscalar_scale2
.Lscale_done2:

    /* k loop over nj */
    movq    %rbp, %rcx                  /* k counter = nj */
    movq    %rdi, %r15                  /* tmp_k_ptr = tmp_row */
    movq    %r11, %rdx                  /* C_row = C_base */
.Lk_loop2:
    vmovsd  (%r15), %xmm3
    vbroadcastsd %xmm3, %ymm3           /* ymm3 = t broadcast */

    /* j vector loop over nl */
    movq    %r13, %r10
    shrq    $2, %r10                    /* nl / 4 */
    je      .Lj_rem2
    movq    %rsi, %r12                  /* D_ptr = D_row */
    movq    %rdx, %r14                  /* C_ptr = C_row */
.Lj_vec_loop2:
    vmovupd (%r14), %ymm4               /* load C */
    vmovupd (%r12), %ymm5               /* load D */
    vfmadd231pd %ymm3, %ymm4, %ymm5     /* D = D + t * C */
    vmovupd %ymm5, (%r12)
    addq    $32, %r14
    addq    $32, %r12
    decq    %r10
    jne     .Lj_vec_loop2
.Lj_rem2:
    movq    %r13, %r10
    andq    $3, %r10                    /* nl % 4 */
    je      .Lj_done2
    /* Use running pointers %r14 (C) and %r12 (D) which already point to remainder start */
.Lscalar_j2:
    vmovsd  (%r14), %xmm4
    vmovsd  (%r12), %xmm5
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r12)
    addq    $8, %r14
    addq    $8, %r12
    decq    %r10
    jne     .Lscalar_j2
.Lj_done2:

    /* Advance to next k */
    addq    $8, %r15                    /* tmp_k_ptr += 8 */
    addq    %r9, %rdx                   /* C_row += nl8 */
    decq    %rcx
    jne     .Lk_loop2

    /* Next i */
    addq    %r9, %rsi                   /* D_row += nl8 */
    leaq    (%rdi,%rbp,8), %rdi         /* tmp_row += nj*8 */
    decq    %rax
    jne     .Li_loop2

.Lsecond_loop_done:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
