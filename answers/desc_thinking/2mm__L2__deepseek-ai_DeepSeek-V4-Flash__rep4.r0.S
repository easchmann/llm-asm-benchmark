/* mm2 - computes D = alpha * A * B * C + beta * D */
    .text
    .globl mm2
    .type mm2, @function

/* 
   Arguments (System V AMD64):
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   xmm0 = alpha
   xmm1 = beta
   r8  = tmp (ni*nj)
   r9  = A (ni*nk)
   8(%rbp) = B
   16(%rbp) = C
   24(%rbp) = D
*/
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          /* alignment */

    /* Load extra arguments (B, C, D) */
    movq  16(%rbp), %r10    /* r10 = B */
    movq  24(%rbp), %r11    /* r11 = C */
    movq  32(%rbp), %rbx    /* rbx = D */

    /* Registers usage:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       r8  = tmp
       r9  = A
       r10 = B
       r11 = C
       rbx = D
    */

    /* Step 1: tmp = alpha * A * B   (size ni × nj) */
    /* We'll compute each element (i,j) of tmp. */
    xorq  %r12, %r12        /* i = 0 */
.Li_loop:
    cmpq  %rdi, %r12
    jae   .Ldone_tmp

    xorq  %r13, %r13        /* j = 0 */
.Lj_loop:
    cmpq  %rsi, %r13
    jae   .Lnext_i

    /* Compute tmp[i*nj + j] = alpha * sum_{k=0..nk-1} A[i*nk+k] * B[k*nj+j] */
    vxorpd %ymm2, %ymm2, %ymm2   /* accumulator in ymm2 */

    xorq  %r14, %r14        /* k = 0 */
.Lk_loop:
    cmpq  %rdx, %r14
    jae   .Laccum_done

    /* Load A[i*nk + k] and B[k*nj + j] as scalars */
    movq  %r12, %rax
    imulq %rdx, %rax        /* i*nk */
    addq  %r14, %rax        /* +k */
    movsd (%r9,%rax,8), %xmm3

    movq  %r14, %rax
    imulq %rsi, %rax        /* k*nj */
    addq  %r13, %rax        /* +j */
    movsd (%r10,%rax,8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    incq  %r14
    jmp   .Lk_loop

.Laccum_done:
    /* multiply by alpha */
    vmulsd %xmm0, %xmm2, %xmm2

    /* store to tmp[i*nj + j] */
    movq  %r12, %rax
    imulq %rsi, %rax
    addq  %r13, %rax
    movsd %xmm2, (%r8,%rax,8)

    incq  %r13
    jmp   .Lj_loop

.Lnext_i:
    incq  %r12
    jmp   .Li_loop

.Ldone_tmp:

    /* Step 2: D = tmp * C + beta * D   (size ni × nl) */
    xorq  %r12, %r12        /* i = 0 */
.Li2_loop:
    cmpq  %rdi, %r12
    jae   .Ldone_all

    xorq  %r13, %r13        /* j = 0 (for output column in D) */
.Lj2_loop:
    cmpq  %rcx, %r13
    jae   .Lnext_i2

    /* Compute sum over k=0..nj-1: tmp[i*nj+k] * C[k*nl+j] */
    vxorpd %ymm2, %ymm2, %ymm2

    xorq  %r14, %r14        /* k = 0 */
.Lk2_loop:
    cmpq  %rsi, %r14
    jae   .Ld_accum_done

    /* tmp[i*nj + k] */
    movq  %r12, %rax
    imulq %rsi, %rax
    addq  %r14, %rax
    movsd (%r8,%rax,8), %xmm3

    /* C[k*nl + j] */
    movq  %r14, %rax
    imulq %rcx, %rax
    addq  %r13, %rax
    movsd (%r11,%rax,8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    incq  %r14
    jmp   .Lk2_loop

.Ld_accum_done:
    /* Load D[i*nl + j] */
    movq  %r12, %rax
    imulq %rcx, %rax
    addq  %r13, %rax
    movsd (%rbx,%rax,8), %xmm3

    /* beta * D */
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    /* store back to D */
    movsd %xmm2, (%rbx,%rax,8)

    incq  %r13
    jmp   .Lj2_loop

.Lnext_i2:
    incq  %r12
    jmp   .Li2_loop

.Ldone_all:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
