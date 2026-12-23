/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp = alpha * A * B      (ni x nj)
 * D   = tmp * C + beta * D (ni x nl)
 *
 * SysV calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8  = tmp
 *   r9  = A
 *   8(%rbp) = B
 *   16(%rbp) = C
 *   24(%rbp) = D
 */

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    sub  $16, %rsp          /* keep stack 16-aligned */

    /* save alpha/beta to stack (they're volatile across nothing, but be safe) */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)

    /* named locals via rbp offsets (after prologue):
     * -8(%rbp)  = alpha
     * -16(%rbp) = beta
     * pushes in order: rbx,r12,r13,r14,r15,rdi(ni),rsi(nj),rdx(nk),rcx(nl),r8(tmp),r9(A)
     * stack after pushes (before sub16): each push -8
     * rbp-8   alpha (we stored manually above into -8/-16, but that collides!)
     *
     * To avoid confusion, redo this cleanly using explicit frame below.
     */
    add $16, %rsp
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    /* restore into a clean frame */
    jmp mm2_start

mm2_start:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* allocate locals:
     * 0(%rsp)  : ni
     * 8(%rsp)  : nj
     * 16(%rsp) : nk
     * 24(%rsp) : nl
     * 32(%rsp) : tmp ptr
     * 40(%rsp) : A ptr
     * 48(%rsp) : B ptr
     * 56(%rsp) : C ptr
     * 64(%rsp) : D ptr
     * 72(%rsp) : alpha (double)
     * 80(%rsp) : beta  (double)
     */
    sub $96, %rsp

    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8,  32(%rsp)
    mov %r9,  40(%rsp)
    mov 16(%rbp), %rax   /* B, from caller stack: rbp+16 = 1st stack arg */
    mov %rax, 48(%rsp)
    mov 24(%rbp), %rax   /* C */
    mov %rax, 56(%rsp)
    mov 32(%rbp), %rax   /* D */
    mov %rax, 64(%rsp)
    movsd %xmm0, 72(%rsp)
    movsd %xmm1, 80(%rsp)

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    /* for i in 0..ni-1:
     *   for j in 0..nj-1: tmp[i*nj+j] = 0
     *   for k in 0..nk-1:
     *       aik = alpha * A[i*nk+k]
     *       for j in 0..nj-1: tmp[i*nj+j] += aik * B[k*nj+j]
     */

    xor %r12, %r12          /* i = 0 */
mm2_i1_loop:
    mov 0(%rsp), %rax
    cmp %rax, %r12
    jge mm2_i1_done

    /* zero tmp row i */
    mov 32(%rsp), %r13      /* tmp base */
    mov 8(%rsp), %rax       /* nj */
    imul %r12, %rax         /* i*nj */
    lea (%r13, %rax, 8), %r13  /* row pointer into tmp */

    xor %r14, %r14          /* j = 0 */
    mov 8(%rsp), %r15       /* nj */
    vxorpd %ymm0, %ymm0, %ymm0
mm2_zero_loop:
    mov %r15, %rax
    sub %r14, %rax
    cmp $4, %rax
    jl mm2_zero_tail
    vmovupd %ymm0, (%r13, %r14, 8)
    add $4, %r14
    jmp mm2_zero_loop
mm2_zero_tail:
    cmp %r15, %r14
    jge mm2_zero_done
    vmovsd %xmm0, (%r13, %r14, 8)
    inc %r14
    jmp mm2_zero_tail
mm2_zero_done:

    /* k loop */
    xor %r14, %r14          /* k = 0 */
mm2_k1_loop:
    mov 16(%rsp), %rax      /* nk */
    cmp %rax, %r14
    jge mm2_k1_done

    /* aik = alpha * A[i*nk + k] */
    mov 40(%rsp), %rax      /* A */
    mov 16(%rsp), %rbx      /* nk */
    imul %r12, %rbx         /* i*nk */
    add %r14, %rbx          /* + k */
    movsd (%rax, %rbx, 8), %xmm1
    movsd 72(%rsp), %xmm2   /* alpha */
    mulsd %xmm2, %xmm1      /* xmm1 = aik */
    vbroadcastsd %xmm1, %ymm1  /* broadcast aik to ymm1 */

    /* B row pointer: B + k*nj */
    mov 48(%rsp), %rbx      /* B */
    mov 8(%rsp), %rax       /* nj */
    imul %r14, %rax         /* k*nj */
    lea (%rbx, %rax, 8), %rbx  /* Brow */

    /* tmp row pointer already in r13 */
    mov %r13, %r9           /* tmp row ptr working copy */

    xor %r15, %r15          /* j = 0 */
    mov 8(%rsp), %r8        /* nj (count) */
mm2_j1_loop:
    mov %r8, %rax
    sub %r15, %rax
    cmp $4, %rax
    jl mm2_j1_tail
    vmovupd (%rbx, %r15, 8), %ymm2      /* B[k, j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm3         /* aik * B */
    vmovupd (%r9, %r15, 8), %ymm4       /* tmp current */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9, %r15, 8)
    add $4, %r15
    jmp mm2_j1_loop
mm2_j1_tail:
    cmp %r8, %r15
    jge mm2_j1_done
    movsd (%rbx, %r15, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r9, %r15, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r9, %r15, 8)
    inc %r15
    jmp mm2_j1_tail
mm2_j1_done:

    inc %r14
    jmp mm2_k1_loop
mm2_k1_done:

    inc %r12
    jmp mm2_i1_loop
mm2_i1_done:

    /* ---------------- Phase 2: D = tmp * C + beta * D ---------------- */
    /* for i in 0..ni-1:
     *   for l in 0..nl-1: D[i*nl+l] *= beta
     *   for j in 0..nj-1:
     *       tij = tmp[i*nj+j]
     *       for l in 0..nl-1: D[i*nl+l] += tij * C[j*nl+l]
     */

    xor %r12, %r12          /* i = 0 */
mm2_i2_loop:
    mov 0(%rsp), %rax
    cmp %rax, %r12
    jge mm2_i2_done

    /* D row pointer */
    mov 64(%rsp), %r13      /* D base */
    mov 24(%rsp), %rax      /* nl */
    imul %r12, %rax
    lea (%r13, %rax, 8), %r13   /* Drow */

    /* scale D row by beta */
    movsd 80(%rsp), %xmm5   /* beta */
    vbroadcastsd %xmm5, %ymm5

    xor %r14, %r14
    mov 24(%rsp), %r15      /* nl */
mm2_scale_loop:
    mov %r15, %rax
    sub %r14, %rax
    cmp $4, %rax
    jl mm2_scale_tail
    vmovupd (%r13, %r14, 8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13, %r14, 8)
    add $4, %r14
    jmp mm2_scale_loop
mm2_scale_tail:
    cmp %r15, %r14
    jge mm2_scale_done
    movsd (%r13, %r14, 8), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, (%r13, %r14, 8)
    inc %r14
    jmp mm2_scale_tail
mm2_scale_done:

    /* tmp row pointer */
    mov 32(%rsp), %r14      /* tmp base */
    mov 8(%rsp), %rax       /* nj */
    imul %r12, %rax
    lea (%r14, %rax, 8), %r14   /* tmprow */

    xor %rbx, %rbx          /* j = 0 */
mm2_j2_loop:
    mov 8(%rsp), %rax       /* nj */
    cmp %rax, %rbx
    jge mm2_j2_done

    movsd (%r14, %rbx, 8), %xmm1   /* tij */
    vbroadcastsd %xmm1, %ymm1

    /* C row pointer: C + j*nl */
    mov 56(%rsp), %r9       /* C */
    mov 24(%rsp), %rax      /* nl */
    imul %rbx, %rax
    lea (%r9, %rax, 8), %r9    /* Crow */

    xor %r15, %r15          /* l = 0 */
    mov 24(%rsp), %r8       /* nl count */
mm2_l_loop:
    mov %r8, %rax
    sub %r15, %rax
    cmp $4, %rax
    jl mm2_l_tail
    vmovupd (%r9, %r15, 8), %ymm2    /* C[j, l..l+3] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vmovupd (%r13, %r15, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %r15, 8)
    add $4, %r15
    jmp mm2_l_loop
mm2_l_tail:
    cmp %r8, %r15
    jge mm2_l_done
    movsd (%r9, %r15, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r13, %r15, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r13, %r15, 8)
    inc %r15
    jmp mm2_l_tail
mm2_l_done:

    inc %rbx
    jmp mm2_j2_loop
mm2_j2_done:

    inc %r12
    jmp mm2_i2_loop
mm2_i2_done:

    vzeroupper
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm2, .-mm2
