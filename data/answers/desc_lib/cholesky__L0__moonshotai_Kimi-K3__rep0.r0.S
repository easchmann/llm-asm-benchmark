/* cholesky.S - x86-64 System V, GNU as (AT&T syntax)
 *
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 * Uses only SSE2 scalar ops, preserving the exact operation order of the
 * reference C code (bitwise-identical floating-point results).
 */
    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    movq    %rdi, %rdx
    shlq    $3, %rdx                /* rdx = row stride in bytes = n*8 */
    xorq    %r8, %r8                /* j = 0 */

.Louter:
    cmpq    %rdi, %r8
    jge     .Lret0                  /* while (j < n) */

    /* r9 = &A[j*n] */
    movq    %r8, %r9
    imulq   %rdx, %r9
    addq    %rsi, %r9

    /* d = A[j*n + j] */
    movsd   (%r9,%r8,8), %xmm0

    /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k]; */
    xorq    %rcx, %rcx              /* k = 0 */
.Ldloop:
    cmpq    %r8, %rcx
    jge     .Lddone
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldloop
.Lddone:

    /* if (!(d > 0.0)) return j + 1;  (ucomisd: NaN/unordered also fails) */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            /* compare xmm0 (d) vs 0.0 */
    ja      .Lpositive              /* CF=0 and ZF=0  =>  d > 0.0 */
    leaq    1(%r8), %rax
    ret

.Lpositive:
    sqrtsd  %xmm0, %xmm0            /* d = sqrt(d) */
    movsd   %xmm0, (%r9,%r8,8)      /* A[j*n+j] = d */

    leaq    1(%r8), %r10            /* i = j + 1 */
.Liloop:
    cmpq    %rdi, %r10
    jge     .Linext                 /* while (i < n) */

    /* r11 = &A[i*n] */
    movq    %r10, %r11
    imulq   %rdx, %r11
    addq    %rsi, %r11

    /* s = A[i*n + j] */
    movsd   (%r11,%r8,8), %xmm1

    /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k]; */
    xorq    %rcx, %rcx              /* k = 0 */
.Lsloop:
    cmpq    %r8, %rcx
    jge     .Lsdone
    movsd   (%r11,%rcx,8), %xmm2    /* A[i*n+k] */
    movsd   (%r9,%rcx,8), %xmm3     /* A[j*n+k] */
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lsloop
.Lsdone:

    divsd   %xmm0, %xmm1            /* s / d */
    movsd   %xmm1, (%r11,%r8,8)     /* A[i*n+j] = s / d */

    incq    %r10
    jmp     .Liloop

.Linext:
    incq    %r8
    jmp     .Louter

.Lret0:
    xorq    %rax, %rax
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
