/* void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Each output element receives its updates in the same order as the
 * reference C code (j = 0..n-1), and no FMA is used, so the results
 * match the reference bit for bit. The second loop nest is vectorized
 * with SSE2 packed operations; each lane performs the same mul/add
 * sequence as the scalar code.
 *
 * Only caller-saved registers are used, so no callee-saved state is
 * pushed or popped.
 */

    .text
    .globl mvt
    .type mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---- */
    movq    %r9, %r11               /* r11 = row pointer, starts at A */
    xorl    %r10d, %r10d            /* i = 0 */
.Lrow1:
    movsd   (%rsi,%r10,8), %xmm0    /* acc = x1[i] */
    xorl    %eax, %eax              /* j = 0 */
.Lcol1:
    movsd   (%r11,%rax,8), %xmm1    /* A[i*n + j] */
    mulsd   (%rcx,%rax,8), %xmm1    /* * y_1[j] */
    addsd   %xmm1, %xmm0            /* acc += product */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcol1
    movsd   %xmm0, (%rsi,%r10,8)    /* x1[i] = acc */
    leaq    (%r11,%rdi,8), %r11     /* next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow1

    /* ---- Part 2: x2[i] += A[j*n+i] * y_2[j] ----
     * j is the outer loop so that each row of A is read contiguously.
     * For a fixed i, x2[i] still receives its updates in j order.
     */
    movq    %r9, %r11               /* r11 = row pointer j*n, starts at A */
    movq    %rdi, %r9
    andq    $-2, %r9                /* r9 = n rounded down to even (vector bound) */
    xorl    %eax, %eax              /* j = 0 */
.Lrow2:
    movsd   (%r8,%rax,8), %xmm2     /* y_2[j] */
    unpcklpd %xmm2, %xmm2           /* broadcast y_2[j] to both lanes */
    xorl    %r10d, %r10d            /* i = 0 */

.Lvec2:
    cmpq    %r9, %r10
    jge     .Ltail2
    movupd  (%r11,%r10,8), %xmm0    /* A[j*n+i], A[j*n+i+1] */
    mulpd   %xmm2, %xmm0            /* * y_2[j] */
    movupd  (%rdx,%r10,8), %xmm1    /* x2[i], x2[i+1] */
    addpd   %xmm0, %xmm1            /* x2 += product */
    movupd  %xmm1, (%rdx,%r10,8)
    addq    $2, %r10
    jmp     .Lvec2

.Ltail2:
    cmpq    %rdi, %r10
    jge     .Lnext2
    movsd   (%r11,%r10,8), %xmm0    /* A[j*n+i] */
    mulsd   %xmm2, %xmm0            /* * y_2[j] */
    addsd   (%rdx,%r10,8), %xmm0    /* + x2[i] */
    movsd   %xmm0, (%rdx,%r10,8)
    
.Lnext2:
    leaq    (%r11,%rdi,8), %r11     /* next row of A */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow2

.Ldone:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
