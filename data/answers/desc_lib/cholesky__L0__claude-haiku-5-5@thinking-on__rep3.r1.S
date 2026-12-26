/* long cholesky(long n, double *A)
 * rdi = n, rsi = A (row-major, in place)
 * Returns 0 on success, or j+1 if the pivot at column j is not positive.
 *
 * Scalar SSE2 with separate mulsd/subsd (no FMA), in the same operation
 * order as the C reference, so results match bit for bit.
 *
 * Register use:
 *   r15 = n            r14 = j            r12 = &A[j][0]
 *   r8  = row stride   r13 = &A[i][0]     rbx = k (d loop) or i (row loop)
 *   rcx = k (s loop)   xmm8 = d
 */
    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15              /* n */
    lea     (,%rdi,8), %r8          /* row stride in bytes = n*8 */
    xor     %r14d, %r14d            /* j = 0 */
    mov     %rsi, %r12              /* rowj = A */

.Lj_loop:
    cmp     %r15, %r14
    jge     .Ldone

    movsd   (%r12,%r14,8), %xmm0    /* d = A[j][j] */
    xor     %ebx, %ebx              /* k = 0 */
.Lk_loop:
    cmp     %r14, %rbx
    jge     .Lk_done
    movsd   (%r12,%rbx,8), %xmm1    /* A[j][k] */
    mulsd   %xmm1, %xmm1            /* A[j][k]*A[j][k] */
    subsd   %xmm1, %xmm0            /* d -= ... */
    inc     %rbx
    jmp     .Lk_loop
.Lk_done:

    /* if (!(d > 0.0)) return j+1 ; unordered/NaN also fails */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0            /* flags from xmm0 vs 0.0 */
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0            /* d = sqrt(d) */
    movsd   %xmm0, (%r12,%r14,8)   /* A[j][j] = d */
    movapd  %xmm0, %xmm8            /* keep d in xmm8 */

    lea     (%r12,%r8), %r13        /* &A[j+1][0] */
    lea     1(%r14), %rbx           /* i = j+1 */
.Li_loop:
    cmp     %r15, %rbx
    jge     .Li_done

    movsd   (%r13,%r14,8), %xmm1    /* s = A[i][j] */
    xor     %ecx, %ecx              /* k = 0 */
.Lik_loop:
    cmp     %r14, %rcx
    jge     .Lik_done
    movsd   (%r13,%rcx,8), %xmm2    /* A[i][k] */
    mulsd   (%r12,%rcx,8), %xmm2    /* * A[j][k] */
    subsd   %xmm2, %xmm1            /* s -= ... */
    inc     %rcx
    jmp     .Lik_loop
.Lik_done:

    divsd   %xmm8, %xmm1            /* s / d */
    movsd   %xmm1, (%r13,%r14,8)   /* A[i][j] = s / d */

    add     %r8, %r13               /* next row i */
    inc     %rbx
    jmp     .Li_loop
.Li_done:

    add     %r8, %r12               /* next row j */
    inc     %r14
    jmp     .Lj_loop

.Lfail:
    lea     1(%r14), %rax           /* return j+1 */
    jmp     .Lret

.Ldone:
    xor     %eax, %eax              /* return 0 */
.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
