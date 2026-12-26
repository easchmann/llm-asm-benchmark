/* syrk: C = alpha*A*A^T + beta*C on the lower triangle of C (row-major).
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * For each row i of C, only columns j = 0..i are recomputed:
 *   C[i*n+j] = alpha * dot(A[i], A[j]) + beta * C[i*n+j]
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r15          /* r15 = C base */
    movq    %rcx, %rbp          /* rbp = A base */

    movq    %rsi, %r11
    andq    $-8, %r11           /* r11 = m rounded down to multiple of 8 */
    movq    %rsi, %r9
    andq    $-4, %r9            /* r9  = m rounded down to multiple of 4 */

    xorq    %rbx, %rbx          /* rbx = i = 0 */
    movq    %r15, %r10          /* r10 = &C[i*n]        (row i of C) */
    movq    %rbp, %r13          /* r13 = &A[i*m]        (row i of A) */

.Li_loop:
    cmpq    %rdi, %rbx
    jae     .Ldone

    xorq    %r12, %r12          /* r12 = j = 0 */
    movq    %rbp, %r14          /* r14 = &A[j*m]        (row j of A) */

.Lj_loop:
    cmpq    %rbx, %r12          /* run while j <= i */
    ja      .Lnext_i

    /* ---- dot product of A row i and A row j ---- */
    vxorpd  %ymm4, %ymm4, %ymm4 /* vector accumulator 0 */
    vxorpd  %ymm6, %ymm6, %ymm6 /* vector accumulator 1 */
    xorq    %rcx, %rcx          /* rcx = k = 0 */

.Lk8:                           /* 8 elements per iteration */
    cmpq    %r11, %rcx
    jae     .Lk4
    vmovupd (%r13,%rcx,8), %ymm5
    vmulpd  (%r14,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd 32(%r13,%rcx,8), %ymm7
    vmulpd  32(%r14,%rcx,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    addq    $8, %rcx
    jmp     .Lk8

.Lk4:                           /* one optional 4-element block */
    cmpq    %r9, %rcx
    jae     .Lhsum
    vmovupd (%r13,%rcx,8), %ymm5
    vmulpd  (%r14,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rcx

.Lhsum:                         /* horizontal sum of ymm4 + ymm6 -> xmm4 */
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lscalar:                       /* scalar tail (k = m&-4 .. m-1) */
    cmpq    %rsi, %rcx
    jae     .Lupdate
    vmovsd  (%r13,%rcx,8), %xmm5
    vmulsd  (%r14,%rcx,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lscalar

.Lupdate:                       /* C[i][j] = alpha*dot + beta*C[i][j] */
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%r10,%r12,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r12,8)

    incq    %r12
    leaq    (%r14,%rsi,8), %r14 /* A row j pointer += m elements */
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbx
    leaq    (%r10,%rdi,8), %r10 /* C row i pointer += n elements */
    leaq    (%r13,%rsi,8), %r13 /* A row i pointer += m elements */
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
