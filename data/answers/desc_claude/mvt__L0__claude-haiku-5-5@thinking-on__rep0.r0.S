/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Arguments (System V AMD64):
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Loop 1 (row-wise dot products, sequential accumulation in j order).
 * Loop 2 (axpy over rows of A, SSE2 packed doubles, 2 elements per step).
 * Only SSE2 instructions are used. No FMA, so the results match the
 * C reference bit for bit. Only caller-saved registers are used.
 */

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---------- Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---------- */
    xorq    %r10, %r10              /* i = 0                        */
    movq    %r9, %rax               /* rax = &A[i*n] (row pointer)  */
.Lrow1:
    movsd   (%rsi,%r10,8), %xmm0    /* xmm0 = x1[i]                 */
    xorq    %r11, %r11              /* j = 0                        */
.Lcol1:
    movsd   (%rax,%r11,8), %xmm1    /* xmm1 = A[i*n+j]             */
    mulsd   (%rcx,%r11,8), %xmm1    /* xmm1 *= y_1[j]              */
    addsd   %xmm1, %xmm0            /* x1[i] accumulates in j order */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lcol1
    movsd   %xmm0, (%rsi,%r10,8)   /* store x1[i]                  */
    leaq    (%rax,%rdi,8), %rax     /* next row of A               */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow1

    /* ---------- Loop 2: x2[i] += A[j*n+i] * y_2[j] ---------- */
    /* Outer loop over j, inner loop over i, so each x2[i] still
     * accumulates its terms in increasing j order.                   */
    movq    %r9, %rax               /* rax = &A[j*n] (row j)       */
    movq    %rdi, %r9
    andq    $-2, %r9                /* r9 = n rounded down to even  */

    xorq    %r10, %r10              /* j = 0                        */
.Lrow2:
    movsd   (%r8,%r10,8), %xmm0     /* xmm0 = y_2[j]               */
    unpcklpd %xmm0, %xmm0           /* broadcast y_2[j] to both lanes */
    xorq    %r11, %r11              /* i = 0                        */

.Lvec2:
    cmpq    %r9, %r11
    jae     .Ltail2
    movupd  (%rax,%r11,8), %xmm1    /* A[j*n+i .. i+1]             */
    mulpd   %xmm0, %xmm1            /* * y_2[j]                    */
    movupd  (%rdx,%r11,8), %xmm2    /* x2[i .. i+1]                */
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdx,%r11,8)
    addq    $2, %r11
    jmp     .Lvec2

.Ltail2:
    cmpq    %rdi, %r11
    jae     .Lnext2
    movsd   (%rax,%r11,8), %xmm1    /* A[j*n+i]                    */
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%r11,8), %xmm1
    movsd   %xmm1, (%rdx,%r11,8)

.Lnext2:
    leaq    (%rax,%rdi,8), %rax     /* next row of A               */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow2

.Ldone:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
