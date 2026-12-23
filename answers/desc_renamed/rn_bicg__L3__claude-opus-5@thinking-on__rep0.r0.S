/* call-id: 503374 */
/*
 *  void fwd_bwd_apply(const double *w, double *g, const double *M,
 *                     long cols, double *h, const double *z, long rows)
 *
 *  M is rows x cols, column-major: M[j*rows + i]
 *      g = M   * w    (rows elements)
 *      h = M^T * z    (cols elements)
 *
 *  Register assignment (System V):
 *      rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z,
 *      16(%rbp) = rows
 *
 *  Strategy: single pass over M.  The matrix is traversed in blocks of
 *  rows so that the touched parts of g and z stay in L1.  For every
 *  column j inside a block we do
 *          g[block] += w[j] * M[block, j]      (AXPY)
 *          h[j]     += dot(M[block, j], z[block])
 */

    .text
    .globl fwd_bwd_apply
    .type  fwd_bwd_apply, @function

#define BLK 512                     /* rows per cache block */

fwd_bwd_apply:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          /* rows */
    movq    %rcx, %r14              /* cols */
    movq    %rdx, %r13              /* M base */
    movq    %r15, %r10
    shlq    $3, %r10                /* byte stride between columns */

/* ---------------- zero g[0..rows-1] ---------------- */
    vxorpd  %xmm8, %xmm8, %xmm8
    xorq    %rax, %rax
    movq    %r15, %r11
    andq    $-4, %r11
    cmpq    %r11, %rax
    jae     2f
1:
    vmovupd %ymm8, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      1b
2:
    cmpq    %r15, %rax
    jae     4f
3:
    vmovsd  %xmm8, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %r15, %rax
    jb      3b
4:

/* ---------------- zero h[0..cols-1] ---------------- */
    xorq    %rax, %rax
    movq    %r14, %r11
    andq    $-4, %r11
    cmpq    %r11, %rax
    jae     6f
5:
    vmovupd %ymm8, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      5b
6:
    cmpq    %r14, %rax
    jae     8f
7:
    vmovsd  %xmm8, (%r8,%rax,8)
    addq    $1, %rax
    cmpq    %r14, %rax
    jb      7b
8:

/* ---------------- loop over row blocks ---------------- */
    xorq    %rbx, %rbx              /* i0 = 0 */

.Lblock:
    movq    %r15, %rax
    subq    %rbx, %rax              /* remaining rows */
    cmpq    $BLK, %rax
    jbe     9f
    movq    $BLK, %rax
9:
    leaq    (%rbx,%rax), %r11       /* r11 = block end (exclusive)   */
    andq    $-8, %rax
    addq    %rbx, %rax
    movq    %rax, %r12              /* r12 = end of 8-wide part      */

    xorq    %rcx, %rcx              /* j = 0 */
    movq    %r13, %rdx              /* &M[j*rows] */

/* ---------------- loop over columns ---------------- */
.Lcol:
    vbroadcastsd (%rdi,%rcx,8), %ymm0   /* w[j] in all lanes */
    vxorpd  %ymm1, %ymm1, %ymm1         /* dot acc 0 */
    vxorpd  %ymm2, %ymm2, %ymm2         /* dot acc 1 */
    vxorpd  %xmm7, %xmm7, %xmm7         /* scalar dot acc */

    movq    %rbx, %rax
    cmpq    %r12, %rax
    jae     .Ltail

.Lv8:
    vmovupd (%rdx,%rax,8), %ymm3
    vmovupd 32(%rdx,%rax,8), %ymm4

    vmulpd  %ymm0, %ymm3, %ymm5
    vmulpd  %ymm0, %ymm4, %ymm6
    vaddpd  (%rsi,%rax,8), %ymm5, %ymm5
    vaddpd  32(%rsi,%rax,8), %ymm6, %ymm6
    vmovupd %ymm5, (%rsi,%rax,8)
    vmovupd %ymm6, 32(%rsi,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm3, %ymm3
    vmulpd  32(%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $8, %rax
    cmpq    %r12, %rax
    jb      .Lv8

.Ltail:
    cmpq    %r11, %rax
    jae     .Lhsum
.Lt1:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm5
    vaddsd  (%rsi,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lt1

.Lhsum:
    vaddpd      %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm7, %xmm1, %xmm1
    vaddsd      (%r8,%rcx,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%r8,%rcx,8)

    addq    %r10, %rdx              /* next column of M */
    addq    $1, %rcx
    cmpq    %r14, %rcx
    jb      .Lcol

    movq    %r11, %rbx              /* i0 = block end */
    cmpq    %r15, %rbx
    jb      .Lblock

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
