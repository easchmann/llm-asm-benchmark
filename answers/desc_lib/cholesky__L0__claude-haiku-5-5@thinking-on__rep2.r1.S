/* cholesky.S - in-place Cholesky factorization (row-major, lower triangle)
 * long cholesky(long n, double *A)
 *
 * Scalar SSE2 implementation. Operations are performed in the same order as
 * the reference C code, so results are bit-identical (no FMA, no reassociation).
 *
 * Register allocation:
 *   r12 = n
 *   r13 = A
 *   r14 = j
 *   r15 = pointer to row j (A + j*n*8)
 *   r8  = pointer to row i (A + i*n*8)
 *   rbx = k
 *   rdx = i
 *   xmm0 = d
 *   xmm1 = s / temporary
 *   xmm2 = temporary product
 */

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12                /* n */
    movq %rsi, %r13                /* A */
    xorq %r14, %r14                /* j = 0 */

.Lj_loop:
    cmpq %r12, %r14
    jge  .Ldone_ok

    /* r15 = row j pointer = A + j*n*8 */
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r15

    /* d = A[j*n + j] */
    movsd (%r15,%r14,8), %xmm0

    /* for k in [0, j): d -= A[j*n+k] * A[j*n+k] */
    xorq %rbx, %rbx
.Lk1_loop:
    cmpq %r14, %rbx
    jge  .Lk1_done
    movsd (%r15,%rbx,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    incq %rbx
    jmp  .Lk1_loop
.Lk1_done:

    /* if (!(d > 0.0)) return j + 1; NaN fails ja, so it is caught too */
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja   .Lpositive
    leaq 1(%r14), %rax
    jmp  .Lepilogue

.Lpositive:
    /* d = sqrt(d); A[j*n+j] = d */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r15,%r14,8)

    /* for i in [j+1, n) */
    leaq 1(%r14), %rdx
.Li_loop:
    cmpq %r12, %rdx
    jge  .Li_done

    /* r8 = row i pointer = A + i*n*8 */
    movq %rdx, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r8

    /* s = A[i*n + j] */
    movsd (%r8,%r14,8), %xmm1

    /* for k in [0, j): s -= A[i*n+k] * A[j*n+k] */
    xorq %rbx, %rbx
.Lk2_loop:
    cmpq %r14, %rbx
    jge  .Lk2_done
    movsd (%r8,%rbx,8), %xmm2
    mulsd (%r15,%rbx,8), %xmm2
    subsd %xmm2, %xmm1
    incq %rbx
    jmp  .Lk2_loop
.Lk2_done:

    /* A[i*n + j] = s / d */
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%r14,8)

    incq %rdx
    jmp  .Li_loop
.Li_done:

    incq %r14
    jmp  .Lj_loop

.Ldone_ok:
    xorq %rax, %rax                /* return 0 */

.Lepilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
