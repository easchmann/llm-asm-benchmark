/* tri_left_apply.S
 *
 * void tri_left_apply(double *X, long cols, const double *L,
 *                     double factor, long dim)
 *
 * Computes X = factor * L^T * X in place.  L is a dim x dim unit lower
 * triangular matrix (diagonal implicitly 1, only the strictly lower part
 * is stored/used), X is dim x cols.  Both are column-major.
 *
 * Result row i is
 *     Xnew(i,:) = factor * ( X(i,:) + sum_{k=i+1}^{dim-1} L(k,i) * X(k,:) )
 * For fixed i the values L(k,i), k = i+1..dim-1, are contiguous in memory,
 * as are the values X(k,j), k = i+1..dim-1, so each update is a dot product.
 * The sum only reads rows k >= i, so sweeping i = 0 .. dim-1 in increasing
 * order is safe for the in-place update.
 *
 * System V AMD64 ABI:
 *   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
 */

        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function

tri_left_apply:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rcx, %r9
        shlq    $3, %r9                 /* r9  = dim*8 (X column stride, bytes) */

        leaq    8(%rdx), %r10           /* r10 = &L(i+1, i) for i = 0           */
        leaq    -1(%rcx), %r11          /* r11 = dim-1-i (dot product length)   */
        leaq    8(%rdi), %r12           /* r12 = &X(i+1, 0) for i = 0           */
        xorl    %r8d, %r8d              /* r8  = i                              */

.Lrow:
        movq    %r12, %r13              /* r13 = &X(i+1, j)                     */
        movq    %rsi, %rbx              /* rbx = column counter                 */

.Lcol:
        /* dot(xmm5) = sum_{t=0}^{r11-1} r10[t] * r13[t] */
        xorl    %eax, %eax              /* element index                        */
        vxorpd  %xmm5, %xmm5, %xmm5     /* accumulator                          */
        movq    %r11, %r14              /* elements remaining                   */
        cmpq    $4, %r14
        jb      .Lscalar                /* short tail: scalar only              */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        cmpq    $8, %r14
        jb      .Lvec4

.Lvec8:                                 /* 8 doubles per iteration              */
        vmovupd (%r10,%rax,8), %ymm3
        vmulpd  (%r13,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd 32(%r10,%rax,8), %ymm4
        vmulpd  32(%r13,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rax
        subq    $8, %r14
        cmpq    $8, %r14
        jae     .Lvec8

.Lvec4:                                 /* one more group of 4 if present       */
        cmpq    $4, %r14
        jb      .Lhsum
        vmovupd (%r10,%rax,8), %ymm3
        vmulpd  (%r13,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
        subq    $4, %r14

.Lhsum:                                 /* reduce ymm1+ymm2 into xmm5           */
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm5

.Lscalar:                               /* remaining 0..3 (or all) elements     */
        testq   %r14, %r14
        je      .Lstore
.Lscalar_loop:
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  (%r13,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5
        incq    %rax
        decq    %r14
        jne     .Lscalar_loop

.Lstore:                                /* X(i,j) = factor * (X(i,j) + dot)     */
        vaddsd  -8(%r13), %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, -8(%r13)

        addq    %r9, %r13               /* next column of X                     */
        decq    %rbx
        jne     .Lcol

        leaq    8(%r10,%r9,1), %r10     /* lptr  += (dim+1)*8                   */
        addq    $8, %r12                /* xstart += 8                          */
        decq    %r11                    /* one fewer subdiagonal element        */
        incq    %r8
        cmpq    %rcx, %r8
        jb      .Lrow

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        vzeroupper
        ret

        .size   tri_left_apply, .-tri_left_apply
        .section .note.GNU-stack,"",@progbits
