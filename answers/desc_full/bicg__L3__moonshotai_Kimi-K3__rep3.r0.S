/* bicg: s = A^T * r ; q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 register arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
 *   7th argument r is passed on the stack at 8(%rsp) on entry.
 *
 * A is n x m, row-major: A[i*m + j].
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* After 5 pushes (40 bytes), the 7th argument is at 48(%rsp). */
    mov     48(%rsp), %rbx          /* rbx = r */

    /* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p */

    mov     %rdi, %r13
    shl     $3, %r13                /* r13 = 8*m    (row stride, bytes) */
    mov     %r13, %r15
    and     $-32, %r15              /* r15 = 8*(m & -4): 4-wide limit  */
    mov     %r13, %r12
    and     $-64, %r12              /* r12 = 8*(m & -8): 8-wide limit  */

    /* ---- s[0..m-1] = 0 ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r10d, %r10d            /* byte offset */
.Lzero_vec:
    cmp     %r15, %r10
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rcx,%r10)
    add     $32, %r10
    jmp     .Lzero_vec
.Lzero_scalar:
    cmp     %r13, %r10
    jae     .Lzero_done
    movq    $0, (%rcx,%r10)
    add     $8, %r10
    jmp     .Lzero_scalar
.Lzero_done:

    /* ---- main loop over rows of A ---- */
    xor     %r14d, %r14d            /* i = 0 */
.Louter:
    vbroadcastsd (%rbx,%r14,8), %ymm7   /* ymm7 = r[i] in all 4 lanes  */
    vxorpd  %ymm4, %ymm4, %ymm4         /* q accumulators (partial     */
    vxorpd  %ymm5, %ymm5, %ymm5         /*   dot products)             */
    xor     %r10d, %r10d                /* byte offset along the row   */

    /* 8-wide: process 8 columns per iteration */
    cmp     %r12, %r10
    jae     .Lmerge8
.Lloop8:
    vmovupd (%rdx,%r10), %ymm0          /* A[i][0..3] (block)          */
    vmovupd 32(%rdx,%r10), %ymm1        /* A[i][4..7]                  */
    vmovupd (%r9,%r10), %ymm2           /* p[0..3]                     */
    vmovupd 32(%r9,%r10), %ymm3         /* p[4..7]                     */
    vmulpd  %ymm2, %ymm0, %ymm8         /* q += A*p                    */
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm1, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm7, %ymm0, %ymm10        /* s += A*r[i]                 */
    vmovupd (%rcx,%r10), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, (%rcx,%r10)
    vmulpd  %ymm7, %ymm1, %ymm12
    vmovupd 32(%rcx,%r10), %ymm13
    vaddpd  %ymm12, %ymm13, %ymm13
    vmovupd %ymm13, 32(%rcx,%r10)
    add     $64, %r10
    cmp     %r12, %r10
    jb      .Lloop8
.Lmerge8:
    vaddpd  %ymm5, %ymm4, %ymm4

    /* 4-wide: at most one block of 4 remains */
    cmp     %r15, %r10
    jae     .Lscalar_setup
    vmovupd (%rdx,%r10), %ymm0
    vmovupd (%r9,%r10), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm7, %ymm0, %ymm10
    vmovupd (%rcx,%r10), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, (%rcx,%r10)
    add     $32, %r10

    /* scalar: fewer than 4 columns remain */
.Lscalar_setup:
    vxorpd  %xmm6, %xmm6, %xmm6         /* scalar q accumulator        */
    cmp     %r13, %r10
    jae     .Lreduce
.Lscalar_tail:
    vmovsd  (%rdx,%r10), %xmm0          /* A[i][j]                     */
    vmovsd  (%r9,%r10), %xmm1           /* p[j]                        */
    vmulsd  %xmm1, %xmm0, %xmm1         /* A[i][j]*p[j]                */
    vaddsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm7, %xmm0, %xmm0         /* A[i][j]*r[i] (low lane)     */
    vaddsd  (%rcx,%r10), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10)
    add     $8, %r10
    cmp     %r13, %r10
    jb      .Lscalar_tail

    /* horizontal sum of ymm4 + scalar remainder -> q[i] */
.Lreduce:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4         /* [a0+a2, a1+a3]              */
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4         /* low = a0+a1+a2+a3           */
    vaddsd  %xmm6, %xmm4, %xmm4         /* + scalar tail               */
    vmovsd  %xmm4, (%r8,%r14,8)         /* q[i] = (A row i) . p        */

    add     %r13, %rdx                  /* advance to next row of A    */
    inc     %r14
    cmp     %rsi, %r14
    jb      .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
