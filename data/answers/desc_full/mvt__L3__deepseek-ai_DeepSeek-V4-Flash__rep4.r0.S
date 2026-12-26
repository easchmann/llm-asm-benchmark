/* mvt.S - implementation of mvt function */
.globl mvt
.type mvt, @function

.text

/*
 * void mvt(long n, double *x1, double *x2, 
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V calling convention:
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 */
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx          /* rcx = n */
    movq    %rsi, %r12          /* r12 = x1 */
    movq    %rdx, %r13          /* r13 = x2 */
    movq    %rcx, %r14          /* r14 = y_1 (was in rcx, keep safe) */
    movq    %r8,  %r15          /* r15 = y_2 */
    movq    %r9,  %rbx          /* rbx = A */

    /* Check if n == 1 */
    cmpq    $1, %rcx
    jne     .Lgeneral

    /* n == 1: just do scalar operations */
    movsd   (%rbx), %xmm0       /* A[0] */
    movsd   (%r14), %xmm1       /* y_1[0] */
    mulsd   %xmm1, %xmm0
    addsd   (%r12), %xmm0       /* x1[0] += A*y_1 */
    movsd   %xmm0, (%r12)

    movsd   (%rbx), %xmm0       /* A[0] (same, symmetric) */
    movsd   (%r15), %xmm1       /* y_2[0] */
    mulsd   %xmm1, %xmm0
    addsd   (%r13), %xmm0       /* x2[0] += A*y_2 */
    movsd   %xmm0, (%r13)

    jmp     .Ldone

.Lgeneral:
    /* For each j from 0 to n-1, compute x1[j] and x2[j] */
    xorq    %r10, %r10          /* r10 = j (row index for x1) */

.Louter_loop:
    cmpq    %rcx, %r10
    jge     .Ldone

    /* Load x1[j] and x2[j] */
    movsd   (%r12,%r10,8), %xmm0
    movsd   (%r13,%r10,8), %xmm1

    /* For x1[j] = sum_{k=0}^{n-1} A[j*n+k] * y_1[k] */
    xorq    %r11, %r11          /* r11 = k (column) */

.Linner_loop_x1:
    cmpq    %rcx, %r11
    jge     .Lend_inner_x1

    /* A[j*n + k] */
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax

    movsd   (%rbx,%rax,8), %xmm2    /* A[i*n+k] */
    movsd   (%r14,%r11,8), %xmm3    /* y_1[k] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r11
    jmp     .Linner_loop_x1

.Lend_inner_x1:
    movsd   %xmm0, (%r12,%r10,8)    /* store x1[j] */

    /* For x2[j] = sum_{k=0}^{n-1} A[k*n+j] * y_2[k] */
    xorq    %r11, %r11          /* r11 = k (row for transpose) */

.Linner_loop_x2:
    cmpq    %rcx, %r11
    jge     .Lend_inner_x2

    /* A[k*n + j] */
    movq    %r11, %rax
    imulq   %rcx, %rax
    addq    %r10, %rax

    movsd   (%rbx,%rax,8), %xmm2    /* A[k*n+j] */
    movsd   (%r15,%r11,8), %xmm3    /* y_2[k] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    jmp     .Linner_loop_x2

.Lend_inner_x2:
    movsd   %xmm1, (%r13,%r10,8)    /* store x2[j] */

    incq    %r10
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
