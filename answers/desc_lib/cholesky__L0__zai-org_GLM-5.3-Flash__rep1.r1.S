/*
 * long cholesky(long n, double *A)
 * A is n x n, row-major: A[i*n + j]
 * Returns 0 on success, or (j+1) of the first leading minor that is not
 * positive definite (also covers the NaN case (!(d > 0.0))).
 *
 * GNU assembler (as), AT&T syntax, x86-64 Linux, System V ABI.
 * Uses only SSE2 scalar double instructions (no function calls).
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    mov     %rdi, %r15              /* r15 = n */
    mov     %rsi, %r14              /* r14 = A */
    xor     %ebx, %ebx              /* j = 0 */

.Louter_loop:
    cmp     %r15, %rbx              /* j >= n ? */
    jge     .Ldone

    mov     %rbx, %rax
    imul    %r15, %rax              /* rax = j * n */
    lea     (%r14,%rax,8), %r12     /* r12 = &A[j*n]  (row j) */

    /* d = A[j*n + j] */
    movsd   (%r12,%rbx,8), %xmm0

    /* d -= A[j*n+k] * A[j*n+k]  for k = 0 .. j-1 */
    xor     %ecx, %ecx              /* k = 0 */
.Lk1_loop:
    cmp     %rbx, %rcx              /* k >= j ? */
    jge     .Lk1_end
    movsd   (%r12,%rcx,8), %xmm1    /* a = A[j*n+k] */
    mulsd   %xmm1, %xmm1            /* a = a*a */
    subsd   %xmm1, %xmm0            /* d -= a*a */
    inc     %rcx
    jmp     .Lk1_loop
.Lk1_end:

    /* if (!(d > 0.0)) return j + 1;  (jbe also covers NaN/unordered) */
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0            /* compare d with 0.0 */
    jbe     .Lfail

    /* d = sqrt(d);  A[j*n+j] = d */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)

    /* for (i = j+1 ; i < n ; i++) : */
    lea     1(%rbx), %r11           /* i = j + 1 */
.Li_loop:
    cmp     %r15, %r11              /* i >= n ? */
    jge     .Lnext_j

    mov     %r11, %rax
    imul    %r15, %rax              /* rax = i * n */
    lea     (%r14,%rax,8), %rdx     /* rdx = &A[i*n]  (row i) */

    /* s = A[i*n + j] */
    movsd   (%rdx,%rbx,8), %xmm2

    /* s -= A[i*n+k] * A[j*n+k]  for k = 0 .. j-1 */
    xor     %ecx, %ecx              /* k = 0 */
.Lk2_loop:
    cmp     %rbx, %rcx              /* k >= j ? */
    jge     .Lk2_end
    movsd   (%rdx,%rcx,8), %xmm3    /* A[i*n+k] */
    movsd   (%r12,%rcx,8), %xmm4    /* A[j*n+k] */
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    inc     %rcx
    jmp     .Lk2_loop
.Lk2_end:

    /* A[i*n+j] = s / d */
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%rbx,8)

    inc     %r11
    jmp     .Li_loop

.Lnext_j:
    inc     %rbx
    jmp     .Louter_loop

.Lfail:
    lea     1(%rbx), %rax           /* return j + 1 */
    jmp     .Lepilogue
.Ldone:
    xor     %eax, %eax              /* return 0 */
.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
