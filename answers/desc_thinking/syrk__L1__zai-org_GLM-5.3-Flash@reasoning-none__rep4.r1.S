/*
 * syrk.S
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * Computes, for the lower triangle (j <= i) of the row-major n x n matrix C:
 *
 *     C[i][j] <- beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *
 * where A is the row-major n x m matrix.  Entries above the diagonal of C
 * are left untouched; C and A do not overlap.
 *
 * Implementation: for every (i, j) with j <= i the dot product of row i and
 * row j of A is evaluated with AVX (256-bit) vector arithmetic -- two
 * independent vector accumulators consume pairs of 4-double chunks, an
 * odd leftover chunk and the m % 4 scalar remainder are handled
 * separately, the 4 lanes are then reduced to a scalar and the C element
 * is updated as beta*C + alpha*dot.
 *
 * IMPORTANT FIX relative to the previous attempt: the scalar remainder is
 * accumulated in a dedicated xmm register (%xmm6), never in the low half
 * of %ymm2.  An xmm-form instruction such as "vaddsd %xmm0, %xmm2, %xmm2"
 * zeroes the upper 128 bits of %ymm2, which would destroy the lane-2 and
 * lane-3 partial sums that the later vextractf128-based reduction needs.
 *
 * No FMA and no AVX-512 instructions are used, no function calls are made.
 *
 * System V AMD64 calling convention, GNU assembler (AT&T) syntax.
 */

    .text
    .p2align 4
    .globl syrk
    .type syrk, @function

/*
 * Arguments on entry:
 *   rdi = n        rsi = m        xmm0 = alpha      xmm1 = beta
 *   rdx = C        rcx = A
 *
 * Register map:
 *   r12 = n                r13 = m            r14 = 8*m (A row stride)
 *   r15 = A base           rbx = C row-i base rbp = &A[i][0]
 *   rdi = 8*n (C row stride)
 *   r9  = i    r11 = j     rax = &A[j][0]
 *   r8  = floor(m/8): number of two-chunk iterations
 *   r10 = ((m >> 2) & 1): leftover single 4-double chunk flag
 *   rcx, rdx, rsi = scratch (counters / row pointers)
 *   xmm14 = alpha     xmm15 = beta
 *   ymm2, ymm5 = dot-product accumulators; ymm0/1/3/4 = loaded data
 *   xmm6 = scalar remainder accumulator (kept separate, see note above)
 */
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp                  /* keep %rsp 16-byte aligned */

    vmovapd %xmm0, %xmm14         /* alpha (scalar) */
    vmovapd %xmm1, %xmm15         /* beta  (scalar) */
    mov %rdi, %r12                /* n */
    mov %rsi, %r13                /* m */
    mov %rcx, %r15                /* A */
    mov %rdx, %rbx                /* C */
    mov %rsi, %r14
    shl $3, %r14                  /* r14 = 8*m : byte offset between A rows */
    shl $3, %rdi                  /* rdi = 8*n : byte offset between C rows */

    xor %r9, %r9                  /* i = 0 */
    mov %r15, %rbp                /* rbp = &A[i][0] */

    /* loop-control constants, depend on m only */
    mov %r13, %r8
    shr $3, %r8                   /* r8 = floor(m/8): full 8-double iterations */
    mov %r13, %r10
    shr $2, %r10
    and $1, %r10                  /* r10 = one extra 4-double chunk? */

.Lrow:
    xor %r11, %r11                /* j = 0 */
    mov %r15, %rax                /* rax = &A[j][0] */

.Lcol:
    vxorpd %ymm2, %ymm2, %ymm2    /* acc0 = 0 */
    vxorpd %ymm5, %ymm5, %ymm5    /* acc1 = 0 */
    vxorpd %xmm6, %xmm6, %xmm6    /* scalar-tail accumulator = 0 */
    mov %rbp, %rdx                /* rdx = &A[i][k] */
    mov %rax, %rsi                /* rsi = &A[j][k] */

    mov %r8, %rcx                 /* number of 8-double (2-chunk) iterations */
    test %rcx, %rcx
    jz 2f
1:
    /* chunk 1 (4 doubles) */
    vmovupd (%rdx), %ymm0         /* A[i][k .. k+3] */
    vmovupd (%rsi), %ymm1         /* A[j][k .. k+3] */
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2   /* acc0 += products */
    /* chunk 2 (4 doubles), independent accumulator */
    vmovupd 32(%rdx), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5   /* acc1 += products */

    add $64, %rdx
    add $64, %rsi
    dec %rcx
    jnz 1b
2:
    test %r10, %r10               /* odd leftover chunk of 4 doubles */
    jz 3f
    vmovupd (%rdx), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add $32, %rdx
    add $32, %rsi
3:
    vaddpd %ymm5, %ymm2, %ymm2    /* merge the two accumulators */

    /* scalar remainder: the last (m % 4) elements.
       Accumulate into %xmm6 (NOT into %xmm2: an xmm-form write would
       zero the upper 128 bits of %ymm2 and lose lanes 2 and 3). */
    mov %r13, %rcx
    and $3, %rcx
    jz 5f
4:
    vmovsd (%rdx), %xmm0          /* A[i][k] */
    vmovsd (%rsi), %xmm1          /* A[j][k] */
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6
    add $8, %rdx
    add $8, %rsi
    dec %rcx
    jnz 4b
5:
    /* horizontal reduction of the 4 lanes (never writes %xmm2) */
    vextractf128 $1, %ymm2, %xmm3 /* xmm3 = [lane2, lane3] */
    vaddpd    %xmm3, %xmm2, %xmm3 /* xmm3 = [lane0+lane2, lane1+lane3] */
    vunpckhpd %xmm3, %xmm3, %xmm4 /* xmm4 = [lane1+lane3, ...] */
    vaddsd    %xmm4, %xmm3, %xmm3 /* full vector dot product */
    vaddsd    %xmm6, %xmm3, %xmm3 /* add the scalar tail */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmulsd %xmm14, %xmm3, %xmm3   /* alpha * dot */
    vmovsd (%rbx,%r11,8), %xmm4   /* C[i][j] (only read for j <= i) */
    vmulsd %xmm15, %xmm4, %xmm4   /* beta * C[i][j] */
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rbx,%r11,8)   /* store only into the lower triangle */

    inc %r11                      /* next j */
    add %r14, %rax                /* &A[j][0] += 8*m */
    cmp %r9, %r11
    jle .Lcol                     /* loop while j <= i */

    inc %r9                       /* next row i */
    add %r14, %rbp                /* &A[i][0] += 8*m */
    add %rdi, %rbx                /* C row base += 8*n */
    cmp %r12, %r9
    jl .Lrow                      /* loop while i < n */

    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
