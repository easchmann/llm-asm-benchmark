    .text
    .globl gemm
    .p2align 4

    /*
     * void gemm(long ni, long nj, long nk, double alpha, double beta,
     *           double *C, const double *A, const double *B)
     *
     * System V x86-64 calling convention:
     *   %rdi = ni
     *   %rsi = nj
     *   %rdx = nk
     *   %rcx = alpha (xmm0)
     *   %r8  = beta  (xmm1)
     *   %r9  = C
     *   [rsp+8] = A
     *   [rsp+16] = B
     */

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    /* 8 pushes = 64 bytes of stack space for saved regs */

    /* Load A and B pointers from stack */
    movq    64(%rsp), %r12      /* A  */
    movq    72(%rsp), %rbp      /* B  */

    /* Load loop bounds */
    movq    %rdi, %r13          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */

    /* Load scalars */
    /* alpha was in %rcx (integer register per the signature, but in System V 
       the 4th-8th args are passed in registers. For doubles, they're in XMM regs.
       But the problem says "double alpha" and "double beta" are parameters 4 and 5.
       In System V, they are passed in %xmm0 and %xmm1. */
    movsd   %xmm0, %xmm12       /* alpha */
    movsd   %xmm1, %xmm13       /* beta  */

    /* Broadcast alpha and beta to all 4 lanes for vector ops */
    vmovddup %xmm12, %ymm12
    vmovddup %xmm13, %ymm13

    /* i = 0 */
    xorq    %r10, %r10

.Li_loop:
    cmpq    %r13, %r10
    jge     .Lend_i

    /* Pointers for current row i */
    /* c_row = C + i * nj */
    movq    %r10, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %r8    /* %r8 = pointer to C[i][0] */

    /* a_row = A + i * nk */
    movq    %r10, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    leaq    (%r12, %rax), %rbx  /* %rbx = pointer to A[i][0] */

    /* ---- Scale row i of C by beta ---- */
    /* Process 4 doubles at a time with AVX, then handle tail */
    movq    %r14, %r11          /* r11 = nj, for vector loop */
    leaq    (%r8), %rax         /* %rax = pointer to C[i][0] */

.Lbeta_vec_loop:
    cmpq    $4, %r11
    jl      .Lbeta_tail
    vmovupd (%rax), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax           /* advance 4 doubles = 32 bytes */
    subq    $4, %r11
    jmp     .Lbeta_vec_loop

.Lbeta_tail:
    testq   %r11, %r11
    je      .Lk_start
    /* r11 is 1, 2, or 3 */
    /* Use scalar double ops for tail */
    xorq    %r10, %r10          /* temp counter */
.Lbeta_scalar_tail:
    cmpq    %r11, %r10
    jge     .Lk_start
    movsd   (%rax), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    incq    %r10
    jmp     .Lbeta_scalar_tail

.Lk_start:
    /* k = 0 */
    xorq    %r11, %r11

.Lk_loop:
    cmpq    %r15, %r11
    jge     .Lnext_i

    /* a_ik = A[i][k], where %rbx points to A[i][0] */
    /* A[i][k] is at %rbx + k * 8 */
    leaq    (%rbx, %r11, 8), %rax   /* pointer to A[i][k] */
    movsd   (%rax), %xmm14          /* a_ik */

    /* Broadcast a_ik to all 4 lanes */
    vmovddup %xmm14, %ymm14

    /* Compute alpha * a_ik broadcast to ymm */
    vmulpd  %ymm12, %ymm14, %ymm14  /* ymm14 = alpha * a_ik */

    /* Now inner j loop: for each j in 0..nj-1:
     *   C[i][j] += ymm14 * B[k][j]
     * B row k starts at B + k * nj
     */
    movq    %r11, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%rbp, %rax), %rax      /* %rax = pointer to B[k][0] */

    /* c_ptr = pointer to C[i][0] (already computed as old %r8) */
    movq    %r14, %r10           /* r10 = nj */
    leaq    (%rax), %r15        /* r15 = pointer to B[k][j], j=0 */
    leaq    (%r8), %r11         /* r11 = pointer to C[i][j], j=0 */

.Lj_vec_loop:
    cmpq    $4, %r10
    jl      .Lj_tail
    vmovupd (%r15), %ymm0       /* load 4 B values */
    vmulpd  %ymm14, %ymm0, %ymm0 /* ymm0 = (alpha*a_ik) * B[k][j..j+3] */
    vmovupd (%r11), %ymm1       /* load 4 C values */
    vaddpd  %ymm0, %ymm1, %ymm1 /* ymm1 = C + product */
    vmovupd %ymm1, (%r11)       /* store back */
    addq    $32, %r15           /* advance B pointer by 32 bytes */
    addq    $32, %r11           /* advance C pointer by 32 bytes */
    subq    $4, %r10
    jmp     .Lj_vec_loop

.Lj_tail:
    testq   %r10, %r10
    je      .Lk_done
    /* r10 is 1, 2, or 3 remaining elements */
    xorq    %r10, %r10          /* use r10 as counter for tail (reusing, so need different reg) */
    movq    %r14, %r10          /* Wait, we need a separate counter. Let's use %r12? No, %r12 is A. 
                                  Let's use a temp. We have %r10, %r11, %r15 used as pointers.
                                  Let's restructure: use %rax as tail counter? No, %rax is used.
                                  Actually, we can just loop r10 times, but r10 holds the count.
                                  Let's save the count and use a counter.
                                  Since we are at the tail, r10 is the number of remaining elements.
                                  We can just loop that many times. */
    /* Let's just do a simple loop. We'll use a temporary register for the loop index. */
    /* Since we've used most registers, let's just do it with a decrementing counter in %r10 itself. */
    /* But we need to advance pointers. Let's use a separate counter. */
    /* Actually, we can just loop r10 times. We'll use %rax as a scratch? No. */
    /* Let's use the fact that we can just do r10 scalar iterations. */
    /* We'll use a temp. Let's save r10 and use rax as counter? No, rax is free now. */
    /* Let's use %rax as the tail loop counter. */
    movq    %r10, %rax
.Lj_scalar_tail:
    testq   %rax, %rax
    jle     .Lk_done
    movsd   (%r15), %xmm0       /* B[k][j] */
    mulsd   %xmm14, %xmm0       /* a_ik * B */
    mulsd   %xmm12, %xmm0       /* alpha * a_ik * B */
    movsd   (%r11), %xmm1       /* C[i][j] */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)
    addq    $8, %r15
    addq    $8, %r11
    decq    %rax
    jmp     .Lj_scalar_tail

.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Lend_i:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
