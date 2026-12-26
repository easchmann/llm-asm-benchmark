/* void tri_left_apply(double *X, long cols, const double *L,
 *                     double factor, long dim)
 *
 * Computes X = factor * L^T * X, in place.
 * L is unit lower triangular (diagonal implicitly 1, only the strictly
 * lower entries L[k + i*dim], k > i, are used).  Both matrices are
 * column-major with leading dimension dim.
 *
 * For every column j:  X[i,j] = factor * ( X[i,j] +
 *                              sum_{k=i+1..dim-1} L[k + i*dim] * X[k,j] )
 *
 * Rows are processed in ascending order i = 0..dim-1.  The sum only
 * touches rows k > i, which have not been overwritten yet, so the
 * in-place update is safe.
 *
 * For fixed (i, j) the dot product runs over k, which is contiguous in
 * both L and X, so it is vectorized with AVX.  Columns are processed in
 * blocks of 4 to share the L loads across four independent dot products.
 *
 * System V ABI: rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
 */

    .text
    .globl  tri_left_apply
    .type   tri_left_apply, @function

tri_left_apply:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = X                  */
    movq    %rsi, %r13              /* r13 = cols               */
    movq    %rdx, %r14              /* r14 = L                  */
    movq    %rcx, %r15              /* r15 = dim                */
    leaq    (, %r15, 8), %rbp       /* rbp = dim*8 (col stride) */
    vmovapd %xmm0, %xmm15           /* scalar copy of factor    */

    xorl    %ebx, %ebx              /* j = 0                    */

/* ------------------------------------------------------------------ */
/* Main loop: blocks of 4 columns                                     */
/* ------------------------------------------------------------------ */
.Lblk4:
    leaq    4(%rbx), %rax
    cmpq    %rax, %r13              /* cols < j+4 -> tail cols  */
    jl      .Ltailcols

    movq    %rbx, %rax
    imulq   %rbp, %rax              /* j*dim*8                  */
    leaq    8(%r12, %rax), %r8      /* r8  = &X[1 + (j+0)*dim]  */
    leaq    (%r8,  %rbp), %r9       /* r9  = &X[1 + (j+1)*dim]  */
    leaq    (%r9,  %rbp), %r10      /* r10 = &X[1 + (j+2)*dim]  */
    leaq    (%r10, %rbp), %r11      /* r11 = &X[1 + (j+3)*dim]  */
    leaq    8(%r14), %rsi           /* rsi = &L[1 + 0*dim]      */
    xorl    %ecx, %ecx              /* i = 0                    */

.Lblk4_i:
    movq    %r15, %rdi
    subq    %rcx, %rdi
    decq    %rdi                    /* n = dim-1-i              */

    vxorpd  %ymm8,  %ymm8,  %ymm8   /* acc col 0                */
    vxorpd  %ymm9,  %ymm9,  %ymm9   /* acc col 1                */
    vxorpd  %ymm10, %ymm10, %ymm10  /* acc col 2                */
    vxorpd  %ymm11, %ymm11, %ymm11  /* acc col 3                */

    xorl    %eax, %eax              /* k = 0                    */
    movq    %rdi, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    jz      .Lblk4_red
.Lblk4_v:                           /* 4 doubles x 4 columns    */
    vmovupd (%rsi, %rax, 8), %ymm0
    vmovupd (%r8,  %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm8, %ymm8
    vmovupd (%r9,  %rax, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm9, %ymm9
    vmovupd (%r10, %rax, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm10, %ymm10
    vmovupd (%r11, %rax, 8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm11, %ymm11
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lblk4_v

.Lblk4_red:                         /* horizontal sums          */
    vextractf128 $1, %ymm8, %xmm5
    vaddpd  %xmm5, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8

    vextractf128 $1, %ymm9, %xmm5
    vaddpd  %xmm5, %xmm9, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm5
    vaddsd  %xmm5, %xmm9, %xmm9

    vextractf128 $1, %ymm10, %xmm5
    vaddpd  %xmm5, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm5
    vaddsd  %xmm5, %xmm10, %xmm10

    vextractf128 $1, %ymm11, %xmm5
    vaddpd  %xmm5, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11

.Lblk4_t:                           /* scalar tail over k       */
    cmpq    %rdi, %rax
    jae     .Lblk4_s
    vmovsd  (%rsi, %rax, 8), %xmm4
    vmulsd  (%r8,  %rax, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm8,  %xmm8
    vmulsd  (%r9,  %rax, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm9,  %xmm9
    vmulsd  (%r10, %rax, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm10, %xmm10
    vmulsd  (%r11, %rax, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11
    incq    %rax
    jmp     .Lblk4_t

.Lblk4_s:                           /* X[i] = factor*(X[i]+dot) */
    vaddsd  -8(%r8),  %xmm8,  %xmm8
    vmulsd  %xmm15, %xmm8,  %xmm8
    vmovsd  %xmm8,  -8(%r8)
    vaddsd  -8(%r9),  %xmm9,  %xmm9
    vmulsd  %xmm15, %xmm9,  %xmm9
    vmovsd  %xmm9,  -8(%r9)
    vaddsd  -8(%r10), %xmm10, %xmm10
    vmulsd  %xmm15, %xmm10, %xmm10
    vmovsd  %xmm10, -8(%r10)
    vaddsd  -8(%r11), %xmm11, %xmm11
    vmulsd  %xmm15, %xmm11, %xmm11
    vmovsd  %xmm11, -8(%r11)

    addq    $8, %r8                 /* advance to row i+2       */
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    %rbp, %rsi              /* L index += dim+1         */
    addq    $8, %rsi
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Lblk4_i

    addq    $4, %rbx
    jmp     .Lblk4

/* ------------------------------------------------------------------ */
/* Remaining columns (< 4), one at a time                             */
/* ------------------------------------------------------------------ */
.Ltailcols:
    cmpq    %r13, %rbx
    jae     .Lret

    movq    %rbx, %rax
    imulq   %rbp, %rax
    leaq    8(%r12, %rax), %r8      /* r8 = &X[1 + j*dim]       */
    leaq    8(%r14), %rsi           /* rsi = &L[1]              */
    xorl    %ecx, %ecx              /* i = 0                    */

.Ltc_i:
    movq    %r15, %rdi
    subq    %rcx, %rdi
    decq    %rdi                    /* n = dim-1-i              */

    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9

    xorl    %eax, %eax              /* k = 0                    */
    movq    %rdi, %rdx
    andq    $-8, %rdx
    testq   %rdx, %rdx
    jz      .Ltc_4
.Ltc_v8:                            /* 8 doubles, 2 accumulators */
    vmovupd (%rsi, %rax, 8), %ymm0
    vmovupd (%r8,  %rax, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    vmovupd 32(%rsi, %rax, 8), %ymm1
    vmovupd 32(%r8,  %rax, 8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm9, %ymm9
    addq    $8, %rax
    cmpq    %rdx, %rax
    jb      .Ltc_v8

.Ltc_4:
    vaddpd  %ymm9, %ymm8, %ymm8
    testq   $4, %rdi                /* one more 4-block?        */
    jz      .Ltc_red
    vmovupd (%rsi, %rax, 8), %ymm0
    vmovupd (%r8,  %rax, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    addq    $4, %rax

.Ltc_red:
    vextractf128 $1, %ymm8, %xmm5
    vaddpd  %xmm5, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8

.Ltc_t:                             /* scalar tail over k       */
    cmpq    %rdi, %rax
    jae     .Ltc_s
    vmovsd  (%rsi, %rax, 8), %xmm4
    vmulsd  (%r8,  %rax, 8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8
    incq    %rax
    jmp     .Ltc_t

.Ltc_s:                             /* X[i] = factor*(X[i]+dot) */
    vaddsd  -8(%r8), %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vmovsd  %xmm8, -8(%r8)

    addq    $8, %r8
    addq    %rbp, %rsi              /* L index += dim+1         */
    addq    $8, %rsi
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Ltc_i

    incq    %rbx
    jmp     .Ltailcols

.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   tri_left_apply, .-tri_left_apply

    .section .note.GNU-stack,"",@progbits
