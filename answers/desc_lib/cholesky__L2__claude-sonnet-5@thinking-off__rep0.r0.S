/*
 * long cholesky(long n, double *A)
 *
 * Computes in-place Cholesky decomposition A = L L^T of the lower
 * triangle of the n x n row-major matrix A. On success returns 0 and
 * the lower triangle (including diagonal) of A holds L.
 * On failure (not positive definite) returns k+1 where k is the
 * smallest index such that the leading (k+1)x(k+1) submatrix is not
 * positive definite.
 *
 * Standard algorithm:
 * for j = 0..n-1:
 *   s = A[j*n+j] - sum_{p=0}^{j-1} L[j*n+p]^2
 *   if s <= 0: return j+1
 *   L[j*n+j] = sqrt(s)
 *   for i = j+1..n-1:
 *     s = A[i*n+j] - sum_{p=0}^{j-1} L[i*n+p]*L[j*n+p]
 *     L[i*n+j] = s / L[j*n+j]
 *
 * Registers:
 *   rdi = n (arg), rsi = A (arg)
 *   r12 = n
 *   r13 = A
 *   r14 = j
 *   r15 = i
 *   rbx = p loop counter / tmp
 */

.globl cholesky
.text
.p2align 4
cholesky:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* A */

    testq %r12, %r12
    jle .Lret_ok           /* n <= 0: nothing to do, return 0 (n>=1 per spec, but be safe) */

    xorq %r14, %r14        /* j = 0 */

.Lj_loop:
    cmpq %r12, %r14
    jge .Lret_ok           /* j >= n -> done, success */

    /* compute diagonal element index: j*n + j */
    movq %r14, %rax
    imulq %r12, %rax
    addq %r14, %rax        /* rax = j*n + j */
    movsd (%r13,%rax,8), %xmm0   /* xmm0 = A[j*n+j] */

    /* sum_{p=0}^{j-1} L[j*n+p]^2 */
    /* base address of row j: r13 + (j*n)*8 */
    movq %r14, %r8
    imulq %r12, %r8        /* r8 = j*n */
    leaq (%r13,%r8,8), %r9 /* r9 = &A[j*n] = row j base */

    xorq %rbx, %rbx        /* p = 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* accumulator vector sum = 0 */
    vxorpd %ymm2, %ymm2, %ymm2

    movq %r14, %rcx        /* rcx = j (loop bound for p) */

    /* vectorized loop: process 4 doubles at a time while p+4 <= j */
.Lsum_diag_vec:
    movq %rcx, %rdx
    subq %rbx, %rdx
    cmpq $4, %rdx
    jl .Lsum_diag_scalar
    vmovupd (%r9,%rbx,8), %ymm3
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $4, %rbx
    jmp .Lsum_diag_vec

.Lsum_diag_scalar:
    /* horizontal reduce ymm1 into xmm0's companion sum xmm1 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* xmm1[0] = total vector sum */

    movsd %xmm1, %xmm2            /* xmm2 = running scalar sum */

.Lsum_diag_tail:
    cmpq %rcx, %rbx
    jge .Lsum_diag_done
    movsd (%r9,%rbx,8), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    incq %rbx
    jmp .Lsum_diag_tail

.Lsum_diag_done:
    subsd %xmm2, %xmm0     /* xmm0 = A[j*n+j] - sum */

    /* if xmm0 <= 0 -> fail, return j+1 */
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm0
    jbe .Lfail

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r13,%rax,8)    /* A[j*n+j] = sqrt(s) */
    movsd %xmm0, %xmm6            /* keep Ljj in xmm6 for division below */

    /* now for i = j+1 .. n-1: compute L[i*n+j] */
    movq %r14, %r15
    incq %r15                      /* i = j+1 */

.Li_loop:
    cmpq %r12, %r15
    jge .Lnext_j

    /* row i base address */
    movq %r15, %r8
    imulq %r12, %r8
    leaq (%r13,%r8,8), %r10        /* r10 = &A[i*n] */

    /* index i*n+j */
    movq %r8, %rax
    addq %r14, %rax
    movsd (%r13,%rax,8), %xmm0     /* xmm0 = A[i*n+j] */

    xorq %rbx, %rbx
    vxorpd %ymm1, %ymm1, %ymm1
    movq %r14, %rcx                /* bound = j */

.Lsum_off_vec:
    movq %rcx, %rdx
    subq %rbx, %rdx
    cmpq $4, %rdx
    jl .Lsum_off_scalar
    vmovupd (%r10,%rbx,8), %ymm3   /* L[i][p..p+3] */
    vmovupd (%r9,%rbx,8), %ymm4    /* L[j][p..p+3] */
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $4, %rbx
    jmp .Lsum_off_vec

.Lsum_off_scalar:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    movsd %xmm1, %xmm2

.Lsum_off_tail:
    cmpq %rcx, %rbx
    jge .Lsum_off_done
    movsd (%r10,%rbx,8), %xmm3
    movsd (%r9,%rbx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %rbx
    jmp .Lsum_off_tail

.Lsum_off_done:
    subsd %xmm2, %xmm0            /* xmm0 = A[i*n+j] - sum */
    divsd %xmm6, %xmm0            /* / Ljj */
    movsd %xmm0, (%r13,%rax,8)    /* store L[i*n+j] */

    incq %r15
    jmp .Li_loop

.Lnext_j:
    incq %r14
    jmp .Lj_loop

.Lfail:
    /* return j+1 */
    movq %r14, %rax
    incq %rax
    jmp .Lrestore

.Lret_ok:
    xorq %rax, %rax

.Lrestore:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
