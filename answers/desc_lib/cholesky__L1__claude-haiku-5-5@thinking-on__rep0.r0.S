/* long cholesky(long n, double *A)
 * In-place Cholesky factorization of a row-major n x n matrix.
 * Returns 0 on success, or j+1 if the pivot at column j is not positive.
 * Uses scalar SSE2 only. Sums are accumulated first and then subtracted,
 * matching the order given in the specification.
 *
 * Register use:
 *   r12 = n          r13 = A        rbx = j
 *   rbp = j*n        r14 = i        r8  = i*n
 *   r15 = k          r9  = j*n + j  rax = scratch index
 */

    .text
    .globl cholesky
    .type  cholesky, @function

cholesky:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12                # r12 = n
    movq  %rsi, %r13                # r13 = A
    xorl  %ebx, %ebx                # j = 0

.Lcol_loop:
    cmpq  %r12, %rbx
    jge   .Ldone_ok

    /* rbp = j*n */
    movq  %rbx, %rbp
    imulq %r12, %rbp

    /* ---- diagonal: d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
    pxor  %xmm0, %xmm0              # sum = 0
    xorl  %r15d, %r15d              # k = 0
    jmp   .Ldk_check
.Ldk_loop:
    leaq  (%rbp,%r15), %rax         # j*n + k
    movsd (%r13,%rax,8), %xmm1      # A[j][k]
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq  %r15
.Ldk_check:
    cmpq  %rbx, %r15
    jl    .Ldk_loop

    leaq  (%rbp,%rbx), %r9          # r9 = j*n + j
    movsd (%r13,%r9,8), %xmm1       # A[j][j]
    subsd %xmm0, %xmm1              # xmm1 = d = A[j][j] - sum

    pxor  %xmm2, %xmm2              # 0.0
    ucomisd %xmm2, %xmm1            # ja taken iff d > 0 (false for NaN)
    ja    .Lpivot_ok
    leaq  1(%rbx), %rax             # fail: return j+1
    jmp   .Lepilogue

.Lpivot_ok:
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r13,%r9,8)       # A[j][j] = sqrt(d)

    /* ---- rows i = j+1 .. n-1 ---- */
    leaq  1(%rbx), %r14             # i = j+1
    movq  %r14, %r8
    imulq %r12, %r8                 # r8 = i*n

.Lrow_loop:
    cmpq  %r12, %r14
    jge   .Lcol_next

    pxor  %xmm0, %xmm0              # sum = 0
    xorl  %r15d, %r15d              # k = 0
    jmp   .Loff_check
.Loff_loop:
    leaq  (%r8,%r15), %rax          # i*n + k
    movsd (%r13,%rax,8), %xmm1      # A[i][k]
    leaq  (%rbp,%r15), %rax         # j*n + k
    movsd (%r13,%rax,8), %xmm2      # A[j][k]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %r15
.Loff_check:
    cmpq  %rbx, %r15
    jl    .Loff_loop

    leaq  (%r8,%rbx), %rax          # i*n + j
    movsd (%r13,%rax,8), %xmm1      # A[i][j]
    subsd %xmm0, %xmm1              # A[i][j] - sum
    movsd (%r13,%r9,8), %xmm2       # A[j][j] (= sqrt(d))
    divsd %xmm2, %xmm1
    movsd %xmm1, (%r13,%rax,8)      # A[i][j] = result

    addq  %r12, %r8                 # i*n += n
    incq  %r14                      # i++
    jmp   .Lrow_loop

.Lcol_next:
    incq  %rbx
    jmp   .Lcol_loop

.Ldone_ok:
    xorl  %eax, %eax                # return 0

.Lepilogue:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
