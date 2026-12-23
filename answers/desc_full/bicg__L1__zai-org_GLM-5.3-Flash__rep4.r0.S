/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m row-major. q[i] = sum_j A[i][j]*p[j]; s[j] += r[i]*A[i][j].
 * Uses AVX/AVX2 (no AVX-512, no FMA3), with scalar tails for the
 * elements not covered by full 4-double vectors.
 *
 * Register usage (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 40(%rsp) = r
 *   rbx = r cursor, r12 = current row of A, r13 = rows remaining,
 *   r14 = m copy, r10 = element index j, rax = scratch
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
    mov  %rdx, %r12            /* current row pointer of A (starts at A[0]) */

    /* ---- zero s[0..m-1] ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %r10d, %r10d
zvec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   ztail
    vmovupd %ymm0, (%rcx,%r10,8)
    add  $4, %r10
    jmp  zvec
ztail:
    cmp  %r14, %r10
    jae  zdone
    vmovsd %xmm0, (%rcx,%r10,8)
    inc  %r10
    jmp  ztail
zdone:

    /* ---- main loop over rows ---- */
rowloop:
    /* q[i] = dot(A row i, p) */
    vxorpd %ymm1, %ymm1, %ymm1
    xor  %r10d, %r10d
dvec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   dtail
    vmovupd (%r12,%r10,8), %ymm2
    vmovupd (%r9,%r10,8),  %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add  $4, %r10
    jmp  dvec
dtail:
    cmp  %r14, %r10
    jae  dhoriz
    vmovsd (%r12,%r10,8), %xmm2
    vmulsd (%r9,%r10,8),  %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc  %r10
    jmp  dtail
dhoriz:
    /* horizontal sum of the 4-lane accumulator */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    add  $8, %r8

    /* s[j] += r[i] * A[i][j] */
    vbroadcastsd (%rbx), %ymm0
    xor  %r10d, %r10d
avec:
    lea  4(%r10), %rax
    cmp  %r14, %rax
    ja   atail
    vmovupd (%r12,%r10,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r10,8)
    add  $4, %r10
    jmp  avec
atail:
    cmp  %r14, %r10
    jae  anext
    vmovsd (%r12,%r10,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rcx,%r10,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%r10,8)
    inc  %r10
    jmp  atail
anext:
    add  $8, %rbx                     /* advance r */
    lea  (%r12,%r14,8), %r12          /* advance to next row of A */
    dec  %r13
    jnz  rowloop

    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
