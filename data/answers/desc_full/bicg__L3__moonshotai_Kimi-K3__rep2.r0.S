/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   s = A^T * r   (s[j] = sum_i A[i*m+j] * r[i],  0 <= j < m)
 *   q = A   * p   (q[i] = sum_j A[i*m+j] * p[j],  0 <= i < n)
 *
 * A is n x m, row-major: A[i*m + j].
 *
 * System V AMD64:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *   8(%rsp) = r   (7th argument, on stack)
 *
 * Register use inside:
 *   rbx  = row pointer (A + i*m)
 *   r12  = i
 *   r13  = row stride in bytes (m*8)
 *   r10  = r
 *   rax  = j,  r11 = trip counter
 *   ymm3 = r[i] broadcast,  ymm2 = q accumulator,  ymm4 = zero
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10              /* load r before touching the stack */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* ---- s[0..m-1] = 0 ---- */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax                 /* j = 0 */
    movq    %rdi, %r11
    shrq    $2, %r11
    je      .Lzs_tail
.Lzs_vec:
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    decq    %r11
    jne     .Lzs_vec
.Lzs_tail:
    movq    %rdi, %r11
    andq    $3, %r11
    je      .Lzs_done
.Lzs_one:
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    decq    %r11
    jne     .Lzs_one
.Lzs_done:

    /* ---- combined row loop: q[i] = dot(row,p); s += row * r[i] ---- */
    leaq    0(,%rdi,8), %r13           /* row stride = m*8 bytes */
    movq    %rdx, %rbx                 /* rbx = &A[0] */
    xorl    %r12d, %r12d               /* i = 0 (n >= 1, loop runs >= 1 time) */

.Lrow:
    vbroadcastsd (%r10,%r12,8), %ymm3  /* ri = r[i] */
    vxorpd  %ymm2, %ymm2, %ymm2        /* q accumulator */
    xorl    %eax, %eax                 /* j = 0 */
    movq    %rdi, %r11
    shrq    $2, %r11
    je      .Lrow_reduce

.Lj4:                                  /* 4 columns at a time */
    vmovupd (%rbx,%rax,8), %ymm0       /* a = A[i][j..j+3] */
    vmulpd  %ymm3, %ymm0, %ymm1        /* a * ri */
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)       /* s[j..j+3] += a*ri */
    vmulpd  (%r9,%rax,8), %ymm0, %ymm1 /* a * p[j..j+3] */
    vaddpd  %ymm1, %ymm2, %ymm2        /* qacc += a*p */
    addq    $4, %rax
    decq    %r11
    jne     .Lj4

.Lrow_reduce:                          /* horizontal sum of ymm2 -> xmm2[0] */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    movq    %rdi, %r11
    andq    $3, %r11
    je      .Lqstore
.Lj1:                                  /* scalar remainder columns */
    vmovsd  (%rbx,%rax,8), %xmm0       /* a = A[i][j] */
    vmulsd  %xmm3, %xmm0, %xmm1        /* a * ri */
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)       /* s[j] += a*ri */
    vmulsd  (%r9,%rax,8), %xmm0, %xmm1 /* a * p[j] */
    vaddsd  %xmm1, %xmm2, %xmm2        /* qacc += a*p */
    incq    %rax
    decq    %r11
    jne     .Lj1

.Lqstore:
    vmovsd  %xmm2, (%r8,%r12,8)        /* q[i] */
    addq    %r13, %rbx                 /* next row */
    incq    %r12
    cmpq    %rsi, %r12
    jne     .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
