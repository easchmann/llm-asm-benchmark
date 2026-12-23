/* call-id: 058876 */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 *   s = A^T * r   (m elements)
 *   q = A   * p   (n elements)
 *
 *   A is n x m, row-major: A[i*m + j]
 *
 * Register map (System V):
 *   rdi = m
 *   rsi = n
 *   rdx = A  (advanced row by row)
 *   rcx = s
 *   r8  = q
 *   r9  = p
 *   r10 = r   (loaded from stack)
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15
    /* 4 pushes = 32 bytes; return address at 32(%rsp); 7th arg at 40(%rsp) */
    movq    40(%rsp), %r10              /* r pointer */

    /* precompute loop bounds for m */
    movq    %rdi, %r14
    andq    $-8, %r14                   /* m & ~7  : 8-wide bound */
    movq    %rdi, %r15
    andq    $-4, %r15                   /* m & ~3  : 4-wide bound */

/* ---------------- zero out s[0..m-1] ---------------- */
    vpxor   %xmm5, %xmm5, %xmm5
    xorq    %rax, %rax
    cmpq    %r14, %rax
    jae     .Lz_tail_chk
.Lz8:
    vmovupd %ymm5, (%rcx,%rax,8)
    vmovupd %ymm5, 32(%rcx,%rax,8)
    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lz8
.Lz_tail_chk:
    cmpq    %rdi, %rax
    jae     .Lz_done
.Lz1:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lz1
.Lz_done:

/* ---------------- main loop over rows i ---------------- */
    xorq    %r12, %r12                  /* i = 0 */

.Louter:
    vbroadcastsd (%r10,%r12,8), %ymm0   /* ymm0 = r[i] broadcast */
    vxorpd  %xmm1, %xmm1, %xmm1         /* q accumulator 0 */
    vxorpd  %xmm9, %xmm9, %xmm9         /* q accumulator 1 */
    xorq    %rbx, %rbx                  /* j = 0 */

    cmpq    %r14, %rbx
    jae     .Lv4_chk

.Lvec8:
    vmovupd (%rdx,%rbx,8), %ymm2        /* A[i][j..j+3]   */
    vmovupd 32(%rdx,%rbx,8), %ymm6      /* A[i][j+4..j+7] */

    /* s[j..] += r[i] * A[i][j..] */
    vmulpd  %ymm0, %ymm2, %ymm3
    vmulpd  %ymm0, %ymm6, %ymm7
    vaddpd  (%rcx,%rbx,8), %ymm3, %ymm3
    vaddpd  32(%rcx,%rbx,8), %ymm7, %ymm7
    vmovupd %ymm3, (%rcx,%rbx,8)
    vmovupd %ymm7, 32(%rcx,%rbx,8)

    /* q[i] += A[i][j..] * p[j..] */
    vmulpd  (%r9,%rbx,8), %ymm2, %ymm4
    vmulpd  32(%r9,%rbx,8), %ymm6, %ymm8
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm9, %ymm9

    addq    $8, %rbx
    cmpq    %r14, %rbx
    jb      .Lvec8

.Lv4_chk:
    cmpq    %r15, %rbx
    jae     .Lhoriz

.Lvec4:
    vmovupd (%rdx,%rbx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  (%rcx,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rbx,8)
    vmulpd  (%r9,%rbx,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jb      .Lvec4

.Lhoriz:
    /* horizontal sum of ymm1 + ymm9 into xmm1 (scalar) */
    vaddpd  %ymm9, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    /* scalar remainder */
    cmpq    %rdi, %rbx
    jae     .Lstore_q
.Ltail:
    vmovsd  (%rdx,%rbx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%rcx,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rbx,8)
    vmulsd  (%r9,%rbx,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Ltail

.Lstore_q:
    vmovsd  %xmm1, (%r8,%r12,8)

    leaq    (%rdx,%rdi,8), %rdx         /* advance to next row of A */
    incq    %r12
    cmpq    %rsi, %r12
    jb      .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
