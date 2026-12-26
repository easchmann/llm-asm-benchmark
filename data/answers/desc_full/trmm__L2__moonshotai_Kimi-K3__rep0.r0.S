/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B = alpha * A^T * B          (B overwritten in place)
 *
 * A is m x m, row-major, unit lower triangular: only A[k*m+i] with k > i
 * is ever read; the diagonal is implicitly 1 and the upper part is ignored.
 * B is m x n, row-major.
 *
 * Row i of the result is:
 *      C[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Result row i only reads input rows k >= i, so processing the rows in
 * increasing order of i is safe to do in place.
 *
 * System V ABI: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r11      # r11 = n * 8   (row stride of B)
    leaq    0(,%rdi,8), %rbp      # rbp = m * 8   (row stride of A)
    vbroadcastsd %xmm0, %ymm14    # ymm14 = [alpha, alpha, alpha, alpha]

    movq    %rcx, %r13            # r13 = &B[i][0]  (current row of B)
    movq    %rdx, %r14            # r14 = &A[i][i]  (diagonal of column i)
    xorl    %r12d, %r12d          # r12 = i = 0
    leaq    -1(%rdi), %r15        # r15 = m-1-i     (number of k terms)

.Li_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    xorl    %ebx, %ebx            # rbx = j = 0

    /* -------- blocks of 8 columns (2 x ymm) -------- */
.Lj8_loop:
    leaq    8(%rbx), %rax
    cmpq    %rsi, %rax
    jg      .Lj8_end              # fewer than 8 columns left

    vmovupd (%r13,%rbx,8), %ymm1    # acc0 = B[i][j   .. j+3]
    vmovupd 32(%r13,%rbx,8), %ymm2  # acc1 = B[i][j+4 .. j+7]

    testq   %r15, %r15
    je      .Lj8_scale
    leaq    (%r14,%rbp), %r8      # r8 = &A[(i+1)*m + i]
    leaq    (%r13,%r11), %r9      # r9 = &B[i+1][0]
    movq    %r15, %r10            # k counter
.Lk8_loop:
    vbroadcastsd (%r8), %ymm3     # ymm3 = A[k][i] (all lanes)
    vmovupd (%r9,%rbx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1   # acc0 += A[k][i] * B[k][j..j+3]
    vmovupd 32(%r9,%rbx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2   # acc1 += A[k][i] * B[k][j+4..j+7]
    addq    %rbp, %r8             # advance to A[k+1][i]
    addq    %r11, %r9             # advance to B[k+1][0]
    decq    %r10
    jne     .Lk8_loop
.Lj8_scale:
    vmulpd  %ymm14, %ymm1, %ymm1  # acc0 *= alpha
    vmulpd  %ymm14, %ymm2, %ymm2  # acc1 *= alpha
    vmovupd %ymm1, (%r13,%rbx,8)
    vmovupd %ymm2, 32(%r13,%rbx,8)
    addq    $8, %rbx
    jmp     .Lj8_loop
.Lj8_end:

    /* -------- scalar tail (0..7 columns) -------- */
.Ljs_loop:
    cmpq    %rsi, %rbx
    jge     .Li_next
    vmovsd  (%r13,%rbx,8), %xmm1  # acc = B[i][j]
    testq   %r15, %r15
    je      .Ljs_scale
    leaq    (%r14,%rbp), %r8
    leaq    (%r13,%r11), %r9
    movq    %r15, %r10
.Lks_loop:
    vmovsd  (%r8), %xmm3
    vmulsd  (%r9,%rbx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1   # acc += A[k][i] * B[k][j]
    addq    %rbp, %r8
    addq    %r11, %r9
    decq    %r10
    jne     .Lks_loop
.Ljs_scale:
    vmulsd  %xmm0, %xmm1, %xmm1   # acc *= alpha (xmm0 still holds alpha)
    vmovsd  %xmm1, (%r13,%rbx,8)
    incq    %rbx
    jmp     .Ljs_loop

.Li_next:
    addq    %r11, %r13            # &B[i+1][0]
    leaq    8(%r14,%rbp), %r14    # &A[i+1][i+1]  (next diagonal)
    incq    %r12
    decq    %r15
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
