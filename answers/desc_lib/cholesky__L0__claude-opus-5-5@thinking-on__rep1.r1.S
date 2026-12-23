/*
 * long cholesky(long n, double *A)
 * rdi = n, rsi = A (row-major n x n, in/out)
 *
 * Register use:
 *   rdx = row stride in bytes (n * 8)
 *   r8  = j
 *   r9  = pointer to row j
 *   r10 = i
 *   r11 = pointer to row i
 *   rcx = k
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    leaq    0(,%rdi,8), %rdx        /* stride = n * 8 */
    xorl    %r8d, %r8d              /* j = 0 */
    movq    %rsi, %r9               /* row j = A */

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    /* d = A[j*n + j]; d -= A[j*n+k]^2 for k < j */
    movsd   (%r9,%r8,8), %xmm0
    xorl    %ecx, %ecx
.Lk1_loop:
    cmpq    %r8, %rcx
    jge     .Lk1_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1_loop
.Lk1_done:

    /* fail if d <= 0 or d is NaN */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .Lfail                  /* taken if d <= 0 or unordered */

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)      /* A[j*n + j] = d */

    /* for i = j+1 .. n-1 */
    leaq    1(%r8), %r10
    leaq    (%r9,%rdx), %r11        /* row i = row j + stride */
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_done

    movsd   (%r11,%r8,8), %xmm1     /* s = A[i*n + j] */
    xorl    %ecx, %ecx
.Lk2_loop:
    cmpq    %r8, %rcx
    jge     .Lk2_done
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk2_loop
.Lk2_done:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%r8,8)     /* A[i*n + j] = s / d */

    incq    %r10
    addq    %rdx, %r11
    jmp     .Li_loop

.Li_done:
    incq    %r8
    addq    %rdx, %r9
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax
    ret

.Ldone:
    xorl    %eax, %eax
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
