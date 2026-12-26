    .text
    .globl  cholesky
    .type   cholesky, @function
/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 * Register usage:
 *   r9  = row stride in bytes (n*8)
 *   rdx = j
 *   r8  = &A[j*n]
 *   r11 = i
 *   r10 = &A[i*n]
 *   rcx = k
 */
cholesky:
    leaq    (,%rdi,8), %r9          /* stride = n * 8 */
    xorl    %edx, %edx              /* j = 0 */
    movq    %rsi, %r8               /* row j pointer */

.Lj_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone

    /* d = A[j*n + j] - sum_{k<j} A[j*n+k]^2 */
    movsd   (%r8,%rdx,8), %xmm0
    xorl    %ecx, %ecx
.Lk1_loop:
    cmpq    %rdx, %rcx
    jge     .Lk1_done
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1_loop
.Lk1_done:

    /* fail if d is not > 0.0 (NaN also fails) */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r8,%rdx,8)     /* A[j*n + j] = d */

    /* loop i = j+1 .. n-1 */
    leaq    1(%rdx), %r11
    leaq    (%r8,%r9), %r10         /* row i pointer */
.Li_loop:
    cmpq    %rdi, %r11
    jge     .Li_done

    movsd   (%r10,%rdx,8), %xmm1    /* s = A[i*n + j] */
    xorl    %ecx, %ecx
.Lk2_loop:
    cmpq    %rdx, %rcx
    jge     .Lk2_done
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   (%r8,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk2_loop
.Lk2_done:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rdx,8)    /* A[i*n + j] = s / d */

    addq    %r9, %r10
    incq    %r11
    jmp     .Li_loop
.Li_done:

    incq    %rdx
    addq    %r9, %r8
    jmp     .Lj_loop

.Lfail:
    leaq    1(%rdx), %rax
    ret

.Ldone:
    xorl    %eax, %eax
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
