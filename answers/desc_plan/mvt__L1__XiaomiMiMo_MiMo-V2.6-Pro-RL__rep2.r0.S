/*
 * mvt — x86-64 assembly (GNU assembler, AT&T syntax, System V AMD64 ABI)
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A);
 *
 *   A : n x n, row-major (A[i][j] = A[i*n + j])
 *
 *   pass 1:  x1[i] += sum_j A[i][j] * y_1[j]
 *   pass 2:  x2[i] += sum_j A[j][i] * y_2[j]
 *
 * Register use
 *   %rbx = n                       (callee saved, pushed/popped)
 *   %rdx = x2                      (kept untouched during pass 1)
 *   %rcx = y_1 base
 *   %r8  = y_2 base
 *   %r9  = A  base
 *   %rsi = running x1 (pass 1) / x2 (pass 2)
 *   %rdi = running y_1 pointer (pass 1) / y_2 pointer (pass 2)
 *   %r10 = row counter (pass 1) / column block base (pass 2)
 *   %r11 = running pointer into A
 *   %rax = inner counters
 *
 * Only SSE2 / AVX / AVX2 instructions are used (all VEX encoded);
 * no AVX-512, no FMA, no calls.  All memory accesses are unaligned.
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    movq    %rdi, %rbx              /* %rbx = n, kept for the whole function */

/* ------------------------------------------------------------------ *
 * Pass 1 : row wise   x1[i] += sum_j A[i][j] * y_1[j]
 *
 * per row i:
 *   %r11 = running pointer in row i of A   (full row consumed, ends at row i+1)
 *   %rdi = running pointer into y_1 (reset to %rcx every row)
 *   %rax = elements left in the row
 *   %rsi = &x1[i]
 *   %ymm0/%ymm1 = two 4-lane accumulators, %xmm6 = scalar tail accumulator
 * ------------------------------------------------------------------ */
    movq    %r9, %r11               /* A row pointer */
    movq    %rbx, %r10              /* rows remaining */

.Lp1_rows:
    movq    %rcx, %rdi              /* y_1 running pointer */
    movq    %rbx, %rax              /* j counter (n elements) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm6, %xmm6, %xmm6     /* scalar tail accumulator */

    /* 8 elements per step (two independent 4-lane accumulators) */
.Lp1_8_check:
    cmpq    $8, %rax
    jl      .Lp1_4_check
    vmovupd 0(%r11),  %ymm2
    vmovupd 0(%rdi),  %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r11), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %r11
    addq    $64, %rdi
    subq    $8,  %rax
    jmp     .Lp1_8_check

    /* one 4-element step if at least 4 remain */
.Lp1_4_check:
    cmpq    $4, %rax
    jl      .Lp1_1_check
    vmovupd 0(%r11), %ymm2
    vmovupd 0(%rdi), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %rdi
    subq    $4,  %rax

    /* scalar tail: 0..3 elements */
.Lp1_1_check:
    testq   %rax, %rax
    jz      .Lp1_reduce
    vmovsd  0(%r11), %xmm2
    vmovsd  0(%rdi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6
    addq    $8, %r11
    addq    $8, %rdi
    decq    %rax
    jmp     .Lp1_1_check

    /* horizontal reduction and x1[i] += sum */
.Lp1_reduce:
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0       /* 4 -> 2 lanes */
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0       /* 2 -> 1 lane */
    vaddsd      %xmm6, %xmm0, %xmm0       /* + scalar tail */
    vaddsd      0(%rsi), %xmm0, %xmm0     /* + old x1[i] */
    vmovsd      %xmm0, 0(%rsi)
    addq    $8, %rsi                      /* next x1 element */
    decq    %r10                          /* %r11 already points at row i+1 */
    jnz     .Lp1_rows

/* ------------------------------------------------------------------ *
 * Pass 2 : column wise   x2[i] += sum_j A[j][i] * y_2[j]
 *
 * Loop over blocks of 4 adjacent columns; for a block the k-th column of
 * every row lives in one contiguous 32-byte chunk of that row, so all A
 * traffic is unit-stride and a broadcast of y_2[j] suffices.
 *
 *   %r10 = column block base pointer (A + 8*c), +32 per block
 *   %rsi = running x2 pointer, +32 per block
 *   %r11 = running pointer inside the block (row stride 8*n)
 *   %rdi = running y_2 pointer (reset to %r8 per block)
 *   %rcx = rows remaining in the block
 *   %ymm0/%ymm1 = two accumulators (break the dependency chain)
 * ------------------------------------------------------------------ */
    movq    %rdx, %rsi                /* running x2 pointer */
    movq    %r9,  %r10                /* column block base = A */
    movq    %rbx, %rax
    shrq    $2,   %rax                /* number of 4-column blocks */
    jz      .Ltail

.Lp2_blocks:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %r10, %r11                /* first row of this block */
    movq    %r8,  %rdi                /* y_2 base */
    movq    %rbx, %rcx

.Lp2_rows:
    cmpq    $2, %rcx
    jl      .Lp2_odd
    /* row j */
    vmovupd      0(%r11), %ymm2       /* A[j][c .. c+3] */
    vbroadcastsd 0(%rdi), %ymm3       /* y_2[j] */
    vmulpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0
    leaq    (%r11,%rbx,8), %r11       /* next row of A */
    /* row j+1 */
    vmovupd      0(%r11), %ymm4
    vbroadcastsd 8(%rdi), %ymm5       /* y_2[j+1] */
    vmulpd      %ymm5, %ymm4, %ymm4
    vaddpd      %ymm4, %ymm1, %ymm1
    leaq    (%r11,%rbx,8), %r11
    addq    $16, %rdi
    subq    $2,  %rcx
    jmp     .Lp2_rows

.Lp2_odd:
    testq   %rcx, %rcx
    jz      .Lp2_store
    /* unpaired last row (n odd) */
    vmovupd      0(%r11), %ymm2
    vbroadcastsd 0(%rdi), %ymm3
    vmulpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

.Lp2_store:
    vmovupd 0(%rsi), %ymm6            /* old x2[c .. c+3] */
    vaddpd  %ymm0, %ymm6, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, 0(%rsi)
    addq    $32, %r10                 /* next column block */
    addq    $32, %rsi
    decq    %rax
    jnz     .Lp2_blocks

/* ------------------------------------------------------------------ *
 * Tail columns:  rem = n mod 4 columns left (0..3)
 *   rem >= 2 : 128-bit two-column path
 *   rem == 1 : scalar one-column path
 * ------------------------------------------------------------------ */
.Ltail:
    movq    %rbx, %rax
    andq    $3,   %rax                /* remaining columns */

.Ltail2:
    cmpq    $2, %rax
    jl      .Ltail1
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %r11
    movq    %r8,  %rdi
    movq    %rbx, %rcx
.Lp2_pair_rows:
    vmovupd  0(%r11), %xmm2           /* A[j][c .. c+1] */
    vmovddup 0(%rdi), %xmm3           /* y_2[j] in both lanes */
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    leaq    (%r11,%rbx,8), %r11
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp2_pair_rows
    vmovupd 0(%rsi), %xmm1            /* old x2[c .. c+1] */
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, 0(%rsi)
    addq    $16, %r10
    addq    $16, %rsi
    subq    $2,  %rax
    jmp     .Ltail2

.Ltail1:
    testq   %rax, %rax
    jz      .Ldone
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %r11
    movq    %r8,  %rdi
    movq    %rbx, %rcx
.Lp2_col_rows:
    vmovsd  0(%r11), %xmm2
    vmulsd  0(%rdi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    leaq    (%r11,%rbx,8), %r11
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp2_col_rows
    vaddsd  0(%rsi), %xmm0, %xmm0     /* + old x2[c] */
    vmovsd  %xmm0, 0(%rsi)
    /* exactly one column by construction */
.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   mvt, .-mvt
