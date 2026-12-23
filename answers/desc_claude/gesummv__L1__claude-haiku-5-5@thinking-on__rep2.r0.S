/* gesummv: y = alpha*A*x + beta*B*x, tmp = A*x
 * void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 * SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
 * Uses SSE2 only. Callee-saved r12, r13 are preserved.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    test    %rdi, %rdi
    jle     .Lend

    push    %r12
    push    %r13

    movapd  %xmm0, %xmm14          /* alpha */
    movapd  %xmm1, %xmm15          /* beta  */

    mov     %rdi, %r12
    shl     $3, %r12               /* row stride in bytes = n*8 */
    mov     %rdi, %r13
    and     $-4, %r13              /* vector limit = n & ~3 */

    xor     %r10, %r10             /* i = 0 */

.Louter:
    xorpd   %xmm2, %xmm2           /* tmp acc, lanes 0-1 */
    xorpd   %xmm3, %xmm3           /* tmp acc, lanes 2-3 */
    xorpd   %xmm4, %xmm4           /* y acc,   lanes 0-1 */
    xorpd   %xmm5, %xmm5           /* y acc,   lanes 2-3 */
    xor     %r11, %r11             /* j = 0 */

.Lvec:
    cmp     %r13, %r11
    jge     .Ltail
    movupd  (%r8,%r11,8), %xmm6        /* x[j..j+1] */
    movupd  16(%r8,%r11,8), %xmm7      /* x[j+2..j+3] */
    movupd  (%rsi,%r11,8), %xmm8       /* A[i][j..j+1] */
    movupd  16(%rsi,%r11,8), %xmm9     /* A[i][j+2..j+3] */
    mulpd   %xmm6, %xmm8
    mulpd   %xmm7, %xmm9
    addpd   %xmm8, %xmm2
    addpd   %xmm9, %xmm3
    movupd  (%rdx,%r11,8), %xmm10      /* B[i][j..j+1] */
    movupd  16(%rdx,%r11,8), %xmm11    /* B[i][j+2..j+3] */
    mulpd   %xmm6, %xmm10
    mulpd   %xmm7, %xmm11
    addpd   %xmm10, %xmm4
    addpd   %xmm11, %xmm5
    add     $4, %r11
    jmp     .Lvec

.Ltail:
    cmp     %rdi, %r11
    jge     .Lreduce
    movsd   (%r8,%r11,8), %xmm6
    movsd   (%rsi,%r11,8), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm2
    movsd   (%rdx,%r11,8), %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm4
    inc     %r11
    jmp     .Ltail

.Lreduce:
    addpd   %xmm3, %xmm2
    addpd   %xmm5, %xmm4

    movapd  %xmm2, %xmm0
    unpckhpd %xmm0, %xmm0
    addsd   %xmm0, %xmm2           /* xmm2 low = tmp[i] */

    movapd  %xmm4, %xmm0
    unpckhpd %xmm0, %xmm0
    addsd   %xmm0, %xmm4           /* xmm4 low = B[i]·x */

    movsd   %xmm2, (%rcx,%r10,8)   /* tmp[i] = A[i]·x */

    mulsd   %xmm14, %xmm2          /* alpha * tmp[i] */
    mulsd   %xmm15, %xmm4          /* beta  * (B[i]·x) */
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r9,%r10,8)   /* y[i] */

    add     %r12, %rsi             /* next row of A */
    add     %r12, %rdx             /* next row of B */
    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter

    pop     %r13
    pop     %r12
.Lend:
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
