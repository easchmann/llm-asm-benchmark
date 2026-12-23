    .text
    .globl mvt
    .type mvt, @function

/* 
   void mvt(long n, double *x1, double *x2, 
            const double *y_1, const double *y_2, const double *A)
   - rdi = n
   - rsi = x1
   - rdx = x2
   - rcx = y_1
   - r8  = y_2
   - r9  = A
*/
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* x1 */
    movq    %rdx, %r14              /* x2 */
    movq    %rcx, %r15              /* y1 */
    movq    %r8, %rbx               /* y2 */
    movq    %r9, %rbp               /* A */

    xorl    %r8d, %r8d              /* i = 0 */
.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Ldone_proc

    /* compute i*n */
    movq    %r8, %rax
    imulq   %r12, %rax              /* rax = i*n */
    movq    %rax, %r9               /* r9 = i*n (offset base) */

    xorpd   %xmm0, %xmm0            /* sum1 */
    xorpd   %xmm1, %xmm1            /* sum2 */

    xorl    %r10d, %r10d            /* j = 0 */
.Lcol_loop:
    cmpq    %r12, %r10
    jge     .Lrow_end_proc

    /* sum1 += A[i*n + j] * y1[j] */
    movq    %r10, %rax
    addq    %r9, %rax               /* i*n + j */
    movsd   (%rbp,%rax,8), %xmm2
    mulsd   (%r15,%r10,8), %xmm2
    addsd   %xmm2, %xmm0

    /* sum2 += A[j*n + i] * y2[j] */
    movq    %r10, %rax
    imulq   %r12, %rax              /* j*n */
    addq    %r8, %rax               /* j*n + i */
    movsd   (%rbp,%rax,8), %xmm2
    mulsd   (%rbx,%r10,8), %xmm2
    addsd   %xmm2, %xmm1

    incq    %r10
    jmp     .Lcol_loop

.Lrow_end_proc:
    /* x1[i] += sum1 */
    movsd   %xmm0, %xmm2
    addsd   (%r13,%r8,8), %xmm2
    movsd   %xmm2, (%r13,%r8,8)

    /* x2[i] += sum2 */
    movsd   %xmm1, %xmm2
    addsd   (%r14,%r8,8), %xmm2
    movsd   %xmm2, (%r14,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone_proc:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
