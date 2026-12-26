/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m, row-major (A[i][j] = A[i*m + j]).
 * Computes:
 *   s[j] = 0 for all j
 *   for each row i:
 *       q[i]  = sum_j A[i][j] * p[j]
 *       s[j] += r[i] * A[i][j]
 *
 * System V AMD64:  rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  40(%rsp)=r (7th arg
 * after 4 pushes: saved regs occupy 32 bytes, return address 8 -> 40).
 *
 * Register plan:
 *   rbx = r cursor, r12 = current row of A, r13 = rows remaining (n),
 *   r14 = m, r10 = element index j, rax = scratch,
 *   ymm0 = zero vector / broadcast r[i], ymm1 = 4-lane dot accumulator,
 *   xmm6 = scalar tail accumulator for the dot product,
 *   ymm2/ymm3/xmm2 = scratch.
 */
    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  40(%rsp), %rbx        /* r */
    mov  %rdi, %r14            /* m */
    mov  %rsi, %r13            /* n */
    mov  %rdx, %r12            /* pointer to current row of A */

    /* ---- s[0..m-1] = 0 ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %r10d, %r10d
.Lz_vec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   .Lz_tail
    vmovupd %ymm0, (%rcx,%r10,8)
    add  $4, %r10
    jmp  .Lz_vec
.Lz_tail:
    cmp  %r14, %r10
    jae  .Lz_done
    vmovsd %xmm0, (%rcx,%r10,8)
    inc  %r10
    jmp  .Lz_tail
.Lz_done:

    /* ---- main loop over rows ---- */
.Lrow:
    /* q[i] = dot(A row i, p) */
    vxorpd %ymm1, %ymm1, %ymm1     /* vector accumulator: 4 lanes */
    vxorpd %xmm6, %xmm6, %xmm6     /* scalar tail accumulator (separate!) */
    xor  %r10d, %r10d
.Ld_vec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   .Ld_tail
    vmovupd (%r12,%r10,8), %ymm2
    vmovupd (%r9,%r10,8),  %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add  $4, %r10
    jmp  .Ld_vec
.Ld_tail:
    cmp  %r14, %r10
    jae  .Ld_horiz
    vmovsd (%r12,%r10,8), %xmm2
    vmulsd (%r9,%r10,8),  %xmm2, %xmm2
    vaddsd %xmm2, %xmm6, %xmm6
    inc  %r10
    jmp  .Ld_tail
.Ld_horiz:
    /* reduce the 4 lanes of ymm1, then add the scalar tail once */
    vextractf128 $1, %ymm1, %xmm2    /* xmm2 = (lane2, lane3) */
    vaddpd  %xmm2, %xmm1, %xmm1      /* lanes: (a0+a2, a1+a3) */
    vhaddpd %xmm1, %xmm1, %xmm1      /* lane0 = (a0+a2)+(a1+a3) */
    vaddsd  %xmm6, %xmm1, %xmm1      /* + scalar tail */
    vmovsd  %xmm1, (%r8)             /* q[i] */
    add  $8, %r8

    /* s[j] += r[i] * A[i][j] */
    vbroadcastsd (%rbx), %ymm0
    xor  %r10d, %r10d
.La_vec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   .La_tail
    vmovupd (%r12,%r10,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r10,8)
    add  $4, %r10
    jmp  .La_vec
.La_tail:
    cmp  %r14, %r10
    jae  .La_next
    vmovsd (%r12,%r10,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rcx,%r10,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%r10,8)
    inc  %r10
    jmp  .La_tail
.La_next:
    add  $8, %rbx                    /* advance r */
    lea  (%r12,%r14,8), %r12         /* advance to next row of A */
    dec  %r13
    jnz  .Lrow

    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
