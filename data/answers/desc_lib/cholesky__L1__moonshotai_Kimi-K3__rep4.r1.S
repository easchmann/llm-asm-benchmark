    .text
    .globl  cholesky
    .type   cholesky, @function
/* long cholesky(long n, double *A)
 *   %rdi = n, %rsi = A
 * Uses:
 *   %r8  = j
 *   %r9  = &A[j][0] (row j base)
 *   %r11 = row stride in bytes = n*8
 *   %rdx = i, %rcx = &A[i][0], %r10 = k
 *   xmm0 = d / sqrt(d), xmm1-xmm3 = temporaries
 * All registers used are caller-saved; no stack frame needed.
 */
cholesky:
    xorl    %r8d, %r8d            /* j = 0 */
    movq    %rsi, %r9             /* r9 = &A[0][0] */
    leaq    (,%rdi,8), %r11       /* r11 = n * 8 (row stride) */

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Lreturn0

    /* d = A[j][j] */
    movsd   (%r9,%r8,8), %xmm0

    /* d -= sum_{k=0}^{j-1} A[j][k]^2   (sequential, ascending k) */
    xorl    %r10d, %r10d          /* k = 0 */
.Lk1_loop:
    cmpq    %r8, %r10
    jge     .Lk1_done
    movsd   (%r9,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addq    $1, %r10
    jmp     .Lk1_loop
.Lk1_done:

    /* test d > 0; jump to fail on d <= 0 or NaN (unordered sets CF,ZF,PF) */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0          /* flags from comparing d against 0 */
    jbe     .Lfail                /* fail when not (d > 0) */

    /* A[j][j] = sqrt(d) */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)

    /* for i = j+1 .. n-1 */
    leaq    1(%r8), %rdx          /* i = j+1 */
    leaq    (%r9,%r11), %rcx      /* rcx = &A[j+1][0] */
.Li_loop:
    cmpq    %rdi, %rdx
    jge     .Lj_next

    /* s = A[i][j] */
    movsd   (%rcx,%r8,8), %xmm2

    /* s -= sum_{k=0}^{j-1} A[i][k]*A[j][k]  (sequential, ascending k) */
    xorl    %r10d, %r10d          /* k = 0 */
.Lk2_loop:
    cmpq    %r8, %r10
    jge     .Lk2_done
    movsd   (%rcx,%r10,8), %xmm3  /* A[i][k] */
    mulsd   (%r9,%r10,8), %xmm3   /* A[i][k]*A[j][k] */
    subsd   %xmm3, %xmm2
    addq    $1, %r10
    jmp     .Lk2_loop
.Lk2_done:

    /* A[i][j] = s / A[j][j] */
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%rcx,%r8,8)

    addq    %r11, %rcx            /* next row i */
    addq    $1, %rdx
    jmp     .Li_loop

.Lj_next:
    addq    %r11, %r9             /* r9 = &A[j+1][0] */
    addq    $1, %r8
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax          /* return j + 1 */
    ret

.Lreturn0:
    xorl    %eax, %eax            /* return 0 */
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
