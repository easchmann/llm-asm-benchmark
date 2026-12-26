/*  trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  Computes B = alpha * A^T * B, where A (m x m) is unit lower triangular
 *  (implicit 1 on the diagonal, only strictly-lower entries A[k][i], k > i,
 *  are used) and B is m x n, both row-major. B is overwritten in place.
 *
 *  For each row i of B (ascending order guarantees rows k > i are still the
 *  original ones, which is what A^T B needs):
 *
 *      B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 *  The j-loop is vectorized with 4-wide (YMM) FMA operations; a scalar
 *  loop handles the remainder when n is not a multiple of 4.
 *
 *  SysV argument registers: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r15              # r15 = A
    movq    %rcx, %r14              # r14 = B
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = n * 8 (row stride of B in bytes)
    movq    %rdi, %r12
    shlq    $3, %r12                # r12 = m * 8 (row stride of A in bytes)
    movq    %rdi, %rsi              # rsi = m  (loop bound, keep untouched)
    xorl    %ebx, %ebx              # rbx = i = 0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha in all lanes

.Lrow_loop:                         # ===================== for i = 0 .. m-1
    movq    %rbx, %rax
    imulq   %r13, %rax              # i * n * 8
    leaq    (%r14,%rax), %r11       # r11 = &B[i][0]
    leaq    -32(%r11,%r13), %r9     # r9  = row end - 32 (vector-loop limit)
    movq    %r11, %r8               # r8  -> current element j of row i

    cmpq    %r8, %r9                # fewer than 32 bytes left?
    ja      .Ltail

.Lvchunk:                           # process 4 columns of row i
    vmovupd (%r8), %ymm1            # acc = B[i][j .. j+3]  (unit diagonal)

    # rdx = &A[i+1][i]  (start of column-i strip below the diagonal)
    movq    %rbx, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %rdx       # A + i*8
    movq    %rbx, %rcx
    incq    %rcx
    imulq   %r12, %rcx              # (i+1) * m * 8
    addq    %rcx, %rdx              # A + i*8 + (i+1)*m*8

    movq    %rsi, %rdi              # k count = m - 1 - i
    subq    %rbx, %rdi
    decq    %rdi

    leaq    (%r8,%r13), %r10        # r10 = &B[i+1][j]
    testq   %rdi, %rdi
    je      .Ljmul

.Lk_loop:
    vbroadcastsd (%rdx), %ymm2      # a = A[k][i]
    vmovupd (%r10), %ymm3           # B[k][j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1 # acc += a * B[k][j..j+3]
    addq    %r12, %rdx              # advance A down column i (stride m)
    addq    %r13, %r10              # next row of B
    decq    %rdi
    jne     .Lk_loop

.Ljmul:
    vmulpd  %ymm1, %ymm0, %ymm1     # scale by alpha
    vmovupd %ymm1, (%r8)            # store 4 results
    addq    $32, %r8
    cmpq    %r9, %r8
    jbe     .Lvchunk

.Ltail:                             # scalar remainder
    leaq    32(%r9), %r9            # r9 = true end of row i
    cmpq    %r9, %r8
    jae     .Lrow_done
.Ltail_loop:
    movsd   (%r8), %xmm1            # acc = B[i][j]

    movq    %rbx, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %rdx       # &A[i][i]... strip start below diag:
    movq    %rbx, %rcx
    incq    %rcx
    imulq   %r12, %rcx              # (i+1) * m * 8
    addq    %rcx, %rdx              # rdx = &A[i+1][i]

    movq    %rsi, %rdi              # k count = m - 1 - i
    subq    %rbx, %rdi
    decq    %rdi
    leaq    (%r8,%r13), %r10        # r10 = &B[i+1][j]

    testq   %rdi, %rdi
    je      .Ltail_store
.Ltail_k:
    movsd   (%r10), %xmm2           # B[k][j]
    mulsd   (%rdx), %xmm2           # * A[k][i]
    addsd   %xmm2, %xmm1
    addq    %r12, %rdx
    addq    %r13, %r10
    decq    %rdi
    jne     .Ltail_k
.Ltail_store:
    mulsd   %xmm0, %xmm1            # * alpha
    movsd   %xmm1, (%r8)
    addq    $8, %r8
    cmpq    %r9, %r8
    jb      .Ltail_loop

.Lrow_done:                         # ================== end of row i
    incq    %rbx
    cmpq    %rsi, %rbx
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, . - trmm
