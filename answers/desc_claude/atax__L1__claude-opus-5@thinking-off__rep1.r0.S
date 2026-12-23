    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m
 * rsi = n
 * rdx = A
 * rcx = x
 * r8  = y
 * r9  = tmp
 */
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* m and n are at least 1, no need to guard against zero trip counts. */

    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %r9,  %r14          /* r14 = tmp */

    /* ---- y[0..n-1] = 0 ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax          /* j = 0 */
    movq    %r13, %r10
    andq    $-4, %r10           /* r10 = n & ~3 */
    je      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %r13, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r8,%rax,8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    /* r11 = row stride in bytes = n*8 */
    movq    %r13, %r11
    shlq    $3, %r11

    xorl    %ebx, %ebx          /* i = 0 */
    movq    %rdx, %rdi          /* rdi = &A[i*n] (row pointer) */

.Lrow_loop:
    /* ---------- pass 1: t = sum_j A[i][j] * x[j] ---------- */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax          /* j = 0 */

    movq    %r13, %r10
    andq    $-8, %r10           /* n & ~7 */
    je      .Ldot_4
.Ldot_8:
    vmovupd (%rdi,%rax,8),   %ymm3
    vmovupd 32(%rdi,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8),   %ymm3, %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .Ldot_8
.Ldot_4:
    vaddpd  %ymm2, %ymm1, %ymm1

    movq    %r13, %r10
    andq    $-4, %r10           /* n & ~3 */
    cmpq    %r10, %rax
    jae     .Ldot_reduce
.Ldot_4_loop:
    vmovupd (%rdi,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Ldot_4_loop

.Ldot_reduce:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    /* scalar tail of the dot product */
    cmpq    %r13, %rax
    jae     .Ldot_done
.Ldot_tail:
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r14,%rbx,8)    /* tmp[i] = t */

    /* ---------- pass 2: y[j] += A[i][j] * t ---------- */
    vbroadcastsd %xmm0, %ymm15
    xorl    %eax, %eax          /* j = 0 */

    movq    %r13, %r10
    andq    $-8, %r10
    je      .Laxpy_4
.Laxpy_8:
    vmovupd (%rdi,%rax,8),   %ymm3
    vmovupd 32(%rdi,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8),   %ymm3, %ymm3
    vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .Laxpy_8
.Laxpy_4:
    movq    %r13, %r10
    andq    $-4, %r10
    cmpq    %r10, %rax
    jae     .Laxpy_tail_chk
.Laxpy_4_loop:
    vmovupd (%rdi,%rax,8), %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Laxpy_4_loop

.Laxpy_tail_chk:
    cmpq    %r13, %rax
    jae     .Laxpy_done
.Laxpy_tail:
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Laxpy_tail
.Laxpy_done:

    addq    %r11, %rdi          /* advance to next row */
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
