/* mm2: D = beta*D + alpha * A * B * C   (using tmp scratch) */
.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    /* Save alpha, beta */
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    /* Load pointer arguments from stack (original offsets + 80 due to pushes+sub) */
    movq 88(%rsp), %rbx   /* tmp */
    movq 96(%rsp), %rbp   /* A   */
    movq 104(%rsp), %r8   /* B   */
    movq 112(%rsp), %r9   /* C   */
    movq 120(%rsp), %r10  /* D   */

    /* Save C and D on stack for later use (they are not needed yet) */
    movq %r9, 16(%rsp)
    movq %r10, 24(%rsp)

    /* Save dimensions in callee-saved registers */
    movq %rdi, %r12   /* ni */
    movq %rsi, %r13   /* nj */
    movq %rdx, %r14   /* nk */
    movq %rcx, %r15   /* nl */

    /* ------------------------------------------------------------------
     * Part 1: tmp = alpha * A * B
     * tmp is ni x nj, A is ni x nk, B is nk x nj
     * ------------------------------------------------------------------ */

    xorq %r11, %r11               /* i = 0 */
.Ltmp_outer:
    cmpq %r12, %r11
    jge .Ltmp_done

    /* tmp_row = tmp + i*nj*8 */
    movq %r11, %rax
    imulq %r13, %rax              /* i*nj */
    shlq $3, %rax
    addq %rbx, %rax               /* tmp_row pointer */
    movq %rax, %rcx

    /* Zero the tmp row (vector + scalar) */
    movq %r13, %rax
    subq $3, %rax                 /* nj-4, loop while j <= nj-4 */
    xorq %rdx, %rdx               /* j = 0 */
.Ltmp_zero_vec:
    cmpq %rax, %rdx
    jg  .Ltmp_zero_scalar
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .Ltmp_zero_vec
.Ltmp_zero_scalar:
    cmpq %r13, %rdx
    jge .Ltmp_zero_done
    movq $0, (%rcx,%rdx,8)
    incq %rdx
    jmp .Ltmp_zero_scalar
.Ltmp_zero_done:

    /* A_row = A + i*nk*8 */
    movq %r11, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rbp, %rax
    movq %rax, %r10               /* A_row */

    xorq %rsi, %rsi               /* k = 0 */
.Ltmp_k_loop:
    cmpq %r14, %rsi
    jge .Ltmp_next_i

    /* load a = alpha * A[i][k] */
    movsd (%r10,%rsi,8), %xmm0
    vmulsd 0(%rsp), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = [a,a,a,a] */

    /* B_row = B + k*nj*8 */
    movq %rsi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r9                /* B_row */

    xorq %rdi, %rdi               /* j = 0 */
    movq %r13, %rax
    subq $3, %rax                 /* nj-4 */
.Ltmp_j_vec:
    cmpq %rax, %rdi
    jg  .Ltmp_j_scalar
    vmovupd (%r9,%rdi,8), %ymm1   /* B[k][j...] */
    vmulpd %ymm0, %ymm1, %ymm2    /* a * B */
    vmovupd (%rcx,%rdi,8), %ymm3  /* tmp_row[j...] */
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .Ltmp_j_vec
.Ltmp_j_scalar:
    cmpq %r13, %rdi
    jge .Ltmp_j_done
    movsd (%r9,%rdi,8), %xmm1     /* B scalar */
    vmulsd %xmm0, %xmm1, %xmm2    /* a * B (xmm0 still scalar a) */
    movsd (%rcx,%rdi,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    movsd %xmm3, (%rcx,%rdi,8)
    incq %rdi
    jmp .Ltmp_j_scalar
.Ltmp_j_done:

    incq %rsi
    jmp .Ltmp_k_loop

.Ltmp_next_i:
    incq %r11
    jmp .Ltmp_outer
.Ltmp_done:

    /* ------------------------------------------------------------------
     * Part 2: scale D by beta
     * D[i][l] *= beta
     * ------------------------------------------------------------------ */

    /* reload D and C pointers from stack */
    movq 24(%rsp), %r10           /* D */
    movq 16(%rsp), %r9            /* C */

    vmovsd 8(%rsp), %xmm0         /* beta */
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = beta */

    xorq %r11, %r11               /* i = 0 */
.Ldscale_outer:
    cmpq %r12, %r11
    jge .Ldscale_done

    /* D_row = D + i*nl*8 */
    movq %r11, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq %r10, %rax
    movq %rax, %rcx               /* D_row */

    xorq %rdx, %rdx               /* l = 0 */
    movq %r15, %rax
    subq $3, %rax                 /* nl-4 */
.Ldscale_vec:
    cmpq %rax, %rdx
    jg  .Ldscale_scalar
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .Ldscale_vec
.Ldscale_scalar:
    cmpq %r15, %rdx
    jge .Ldscale_done
    movsd (%rcx,%rdx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%rcx,%rdx,8)
    incq %rdx
    jmp .Ldscale_scalar
.Ldscale_done:
    incq %r11
    jmp .Ldscale_outer
.Ldscale_done:

    /* ------------------------------------------------------------------
     * Part 3: D = D + tmp * C
     * tmp is ni x nj, C is nj x nl, D is ni x nl
     * ------------------------------------------------------------------ */

    xorq %r11, %r11               /* i = 0 */
.Lmac_outer:
    cmpq %r12, %r11
    jge .Lmac_done

    /* D_row = D + i*nl*8 */
    movq %r11, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq %r10, %rax
    movq %rax, %rcx               /* D_row */

    /* tmp_row = tmp + i*nj*8 */
    movq %r11, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rbx, %rax
    movq %rax, %r8                /* tmp_row */

    xorq %rsi, %rsi               /* k = 0 */
.Lmac_k_loop:
    cmpq %r13, %rsi
    jge .Lmac_next_i

    /* load t = tmp[i][k] and broadcast */
    movsd (%r8,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* C_row = C + k*nl*8 */
    movq %rsi, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %rsi_c? /* Use rdx for C_row (C base is in r9) */
    /* Actually we need another register; we'll use rdx */
    movq %rax, %rdx               /* C_row */

    xorq %rdi, %rdi               /* l = 0 */
    movq %r15, %rax
    subq $3, %rax                 /* nl-4 */
.Lmac_l_vec:
    cmpq %rax, %rdi
    jg  .Lmac_l_scalar
    vmovupd (%rdx,%rdi,8), %ymm1  /* C[k][l...] */
    vmulpd %ymm0, %ymm1, %ymm2    /* t * C */
    vmovupd (%rcx,%rdi,8), %ymm3  /* D[i][l...] */
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .Lmac_l_vec
.Lmac_l_scalar:
    cmpq %r15, %rdi
    jge .Lmac_l_done
    movsd (%rdx,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm2    /* t * C */
    movsd (%rcx,%rdi,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    movsd %xmm3, (%rcx,%rdi,8)
    incq %rdi
    jmp .Lmac_l_scalar
.Lmac_l_done:

    incq %rsi
    jmp .Lmac_k_loop

.Lmac_next_i:
    incq %r11
    jmp .Lmac_outer
.Lmac_done:

    /* Restore registers and return */
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
