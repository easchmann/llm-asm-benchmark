/* mm2: D = beta*D + alpha*(A*B)*C, using AVX/FMA */
    .text
    .globl mm2

/* System V AMD64 calling convention:
   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
   7th=tmp, 8th=A, 9th=B, 10th=C, 11th=D on stack
*/
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp          /* local space: alpha, beta, C, D */

    /* save alpha, beta, C, D */
    movsd %xmm0, 0(%rsp)    /* alpha */
    movsd %xmm1, 8(%rsp)    /* beta */
    movq 40(%rbp), %rax     /* C */
    movq 48(%rbp), %rdx     /* D */
    movq %rax, 16(%rsp)     /* save C */
    movq %rdx, 24(%rsp)     /* save D */

    /* load matrix pointers */
    movq 16(%rbp), %r8      /* tmp */
    movq 24(%rbp), %r9      /* A */
    movq 32(%rbp), %rbx     /* B */

    /* dimensions */
    movq %rdi, %r12         /* ni */
    movq %rsi, %r13         /* nj */
    movq %rdx, %r14         /* nk */
    movq %rcx, %r15         /* nl */

    /* -----------------------------------------------------------------
       Phase 1: tmp = alpha * A * B
       ----------------------------------------------------------------- */
    xorq %rsi, %rsi         /* i = 0 */
.L1_i:
    cmpq %r12, %rsi
    jge .L1_i_end

    /* A_row = A + i*nk */
    movq %rsi, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %rdx  /* rdx = A_row */

    /* tmp_row = tmp + i*nj */
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r10  /* r10 = tmp_row */

    xorq %rdi, %rdi          /* j = 0 */

    /* vector block, j .. j+3 */
.L1_j_vec:
    leaq 3(%rdi), %rax
    cmpq %r13, %rax
    jge .L1_j_scalar

    leaq (%r10,%rdi,8), %r11 /* r11 = &tmp[i*nj+j] */

    vxorpd %ymm0, %ymm0, %ymm0   /* acc = 0 */

    xorq %rcx, %rcx          /* k = 0 */
.L1_k_vec:
    cmpq %r14, %rcx
    jge .L1_k_vec_done

    /* a = alpha * A_row[k] */
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd 0(%rsp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1    /* ymm1 = {a,a,a,a} */

    /* load B[k*nj + j .. j+3] */
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    leaq (%rbx,%rax,8), %rax
    vmovupd (%rax), %ymm2

    /* acc += a * B */
    vfmadd231pd %ymm2, %ymm1, %ymm0

    incq %rcx
    jmp .L1_k_vec
.L1_k_vec_done:
    vmovupd %ymm0, (%r11)    /* store acc */
    addq $4, %rdi
    jmp .L1_j_vec

    /* scalar remainder for j */
.L1_j_scalar:
    cmpq %r13, %rdi
    jge .L1_i_next
    /* one column j */
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx
.L1_k_scalar:
    cmpq %r14, %rcx
    jge .L1_k_scalar_done
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd 0(%rsp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    leaq (%rbx,%rax,8), %rax
    vmovsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .L1_k_scalar
.L1_k_scalar_done:
    leaq (%r10,%rdi,8), %rax
    vmovsd %xmm0, (%rax)
    incq %rdi
    jmp .L1_j_scalar

.L1_i_next:
    incq %rsi
    jmp .L1_i
.L1_i_end:

    /* -----------------------------------------------------------------
       Phase 2: D = beta*D + tmp * C
       ----------------------------------------------------------------- */
    movq 16(%rsp), %rcx      /* C */
    movq 24(%rsp), %rdx      /* D */

    xorq %rsi, %rsi          /* i = 0 */
.L2_i:
    cmpq %r12, %rsi
    jge .L2_i_end

    /* D_row = D + i*nl */
    movq %rsi, %rax
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %r10 /* r10 = D_row */

    /* tmp_row = tmp + i*nj */
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r11  /* r11 = tmp_row */

    xorq %rdi, %rdi          /* j = 0 */

    /* vector block j .. j+3 */
.L2_j_vec:
    leaq 3(%rdi), %rax
    cmpq %r15, %rax
    jge .L2_j_scalar

    /* ymm0 = beta * D_row[j..j+3] */
    leaq (%r10,%rdi,8), %rbx
    vmovupd (%rbx), %ymm0
    vbroadcastsd 8(%rsp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    xorq %rax, %rax          /* k = 0 */
.L2_k_vec:
    cmpq %r13, %rax
    jge .L2_k_vec_done

    /* t = tmp_row[k], broadcast */
    vmovsd (%r11,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    /* load C[k*nl + j .. j+3] */
    movq %rax, %rbx
    imulq %r15, %rbx
    addq %rdi, %rbx
    leaq (%rcx,%rbx,8), %rbx
    vmovupd (%rbx), %ymm3

    /* ymm0 += t * C[row] */
    vfmadd231pd %ymm3, %ymm2, %ymm0

    incq %rax
    jmp .L2_k_vec
.L2_k_vec_done:
    leaq (%r10,%rdi,8), %rbx
    vmovupd %ymm0, (%rbx)

    addq $4, %rdi
    jmp .L2_j_vec

    /* scalar remainder for j */
.L2_j_scalar:
    cmpq %r15, %rdi
    jge .L2_i_next

    /* xmm0 = beta*D_row[j] */
    leaq (%r10,%rdi,8), %rbx
    vmovsd (%rbx), %xmm0
    vmovsd 8(%rsp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0

    xorq %rax, %rax          /* k = 0 */
.L2_k_scalar:
    cmpq %r13, %rax
    jge .L2_k_scalar_done

    vmovsd (%r11,%rax,8), %xmm1   /* t */
    movq %rax, %rbx
    imulq %r15, %rbx
    addq %rdi, %rbx
    leaq (%rcx,%rbx,8), %rbx
    vmovsd (%rbx), %xmm2          /* C[k][j] */
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rax
    jmp .L2_k_scalar
.L2_k_scalar_done:
    leaq (%r10,%rdi,8), %rbx
    vmovsd %xmm0, (%rbx)

    incq %rdi
    jmp .L2_j_scalar

.L2_i_next:
    incq %rsi
    jmp .L2_i
.L2_i_end:

    /* epilogue */
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
