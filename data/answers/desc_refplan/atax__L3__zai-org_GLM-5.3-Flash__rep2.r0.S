/* void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * y = A^T * (A * x)
 * tmp is used to hold the intermediate m-vector s = A * x.
 *
 * System V AMD64: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
 *
 * Register usage:
 *   %rax - byte stride of one row of A (8*n), computed once
 *   %rdi - row counter, counts remaining rows down from m
 *   %rsi - n (upper limit of the scalar tail loops)
 *   %rdx - pointer to current row of A, advances by 8*n bytes per row
 *   %rcx - pointer to x
 *   %r8  - pointer to y
 *   %r9  - pointer to tmp[i], advances by 8 bytes per row
 *   %r10 - column index j
 *   %r11 - n & ~3 (end of the vectorized part)
 *   ymm0/ymm1 - dot product scratch, ymm2 - dot product accumulator
 *   ymm3/ymm5 - y-update scratch, ymm4 - broadcast of s
 */
    .text
    .globl atax
    .type  atax, @function
atax:
    leaq    (,%rsi,8), %rax        /* %rax = 8*n bytes per row of A */

    movq    %rsi, %r11
    andq    $-4, %r11              /* %r11 = n rounded down to multiple of 4 */

    /* ---- 1. clear y[0..n-1] (y is output-only, initial contents undefined) ---- */
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %r10d, %r10d
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_tail
    vmovupd %ymm0, (%r8,%r10,8)    /* zero 4 doubles */
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_tail:
    cmpq    %rsi, %r10
    jae     .Lclear_done
    vmovsd  %xmm0, (%r8,%r10,8)    /* zero the remaining n mod 4 doubles */
    incq    %r10
    jmp     .Lclear_tail
.Lclear_done:

    /* ---- 2. row loop ---- */
.Lrow:
    /* 2a. dot product s = sum_j A[i][j] * x[j] */
    vpxor   %ymm2, %ymm2, %ymm2
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_mid
    vmovupd (%rdx,%r10,8), %ymm0
    vmulpd  (%rcx,%r10,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2     /* 4 partial sums in 4 lanes */
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_mid:
    vextractf128 $1, %ymm2, %xmm0   /* %xmm0 = lane1 | lane0 */
    vaddpd  %xmm2, %xmm0, %xmm0     /* %xmm0 = (l3+l1) | (l2+l0) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* %xmm0 = l0+l1+l2+l3 in both lanes */
.Ldot_tail:
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_tail
.Ldot_done:

    /* 2b. tmp[i] = s */
    vmovsd  %xmm0, (%r9)

    /* 2c. y[j] += A[i][j] * s for all j */
    vbroadcastsd %xmm0, %ymm4       /* AVX2: broadcast s to all 4 lanes */
    xorl    %r10d, %r10d
.Lup_vec:
    cmpq    %r11, %r10
    jae     .Lup_tail
    vmovupd (%rdx,%r10,8), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd (%r8,%r10,8), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lup_vec
.Lup_tail:
    cmpq    %rsi, %r10
    jae     .Lup_done
    vmovsd  (%rdx,%r10,8), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  (%r8,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    incq    %r10
    jmp     .Lup_tail
.Lup_done:

    /* 2d. advance row pointer and tmp pointer, next row */
    addq    %rax, %rdx              /* A row pointer += 8*n */
    addq    $8, %r9                 /* tmp pointer += 8 */
    decq    %rdi
    jne     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
