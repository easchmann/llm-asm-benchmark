/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone
    testq   %rdx, %rdx
    jle     .Ldone

    /* Save args into stable registers.
       rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
       alpha in xmm0, beta in xmm1 */

    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* C */
    movq    %r8,  %rbx      /* A */
    movq    %r9,  %rbp      /* B */

    /* broadcast alpha, beta to ymm registers */
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = alpha x4 */
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   /* ymm1 = beta x4 */

    /* i loop counter in r10, row pointer arithmetic via offsets */
    xorq    %r10, %r10      /* i = 0 */

.Lloop_i:
    cmpq    %r12, %r10
    jge     .Ldone

    /* Crow = C + i*nj  (in doubles) */
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r9   /* r9 = Crow pointer, reuse r9 (B no longer needed via r9; B is in rbp) */

    /* Step 1: Crow[j] = beta * Crow[j] for j in [0, nj) */
    xorq    %rcx, %rcx      /* j = 0 */
    movq    %r13, %rdx
    andq    $-4, %rdx        /* nj rounded down to multiple of 4 */

.Lscale_vec:
    cmpq    %rdx, %rcx
    jge     .Lscale_tail
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    cmpq    %r13, %rcx
    jge     .Lscale_done
    vmovsd  (%r9,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lscale_tail

.Lscale_done:
    /* Step 2: for k in [0, nk): Crow[j] += alpha * A[i][k] * B[k][j] */
    /* Arow = A + i*nk */
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %r8   /* r8 = Arow pointer (A no longer needed otherwise) */

    xorq    %r11, %r11      /* k = 0 */

.Lloop_k:
    cmpq    %r14, %r11
    jge     .Lnext_i

    /* a = Arow[k] */
    vmovsd  (%r8,%r11,8), %xmm3
    /* scaled = alpha * a  (scalar) */
    vmulsd  %xmm0, %xmm3, %xmm3
    /* broadcast scaled to ymm4 */
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm4

    /* Brow = B + k*nj */
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rbp,%rax,8), %rdi   /* Brow pointer */

    xorq    %rcx, %rcx      /* j = 0 */
    movq    %r13, %rdx
    andq    $-4, %rdx

.Lk_inner_vec:
    cmpq    %rdx, %rcx
    jge     .Lk_inner_tail
    vmovupd (%rdi,%rcx,8), %ymm5     /* B[k][j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm6      /* C[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lk_inner_vec

.Lk_inner_tail:
    cmpq    %r13, %rcx
    jge     .Lk_inner_done
    vmovsd  (%rdi,%rcx,8), %xmm5
    vmovsd  (%r9,%rcx,8), %xmm6
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lk_inner_tail

.Lk_inner_done:
    incq    %r11
    jmp     .Lloop_k

.Lnext_i:
    incq    %r10
    jmp     .Lloop_i

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
