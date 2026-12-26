/* mvt: x1 += A y_1, x2 += A^T y_2
   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
   A is n x n, row-major (double). */

    .text
    .globl mvt
mvt:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rbp = n * 8 (stride for column pointer) */
    movq    %rdi, %rbp
    shlq    $3, %rbp

    xorl    %r10d, %r10d            /* i = 0 */
    movq    %r9, %r12               /* row_ptr = A */
    movq    %r9, %r13               /* col_ptr = A */

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    xorpd   %xmm0, %xmm0            /* s1 = 0 */
    xorpd   %xmm1, %xmm1            /* s2 = 0 */

    movq    %rcx, %r14              /* y1_ptr = y_1 */
    movq    %r8, %r15               /* y2_ptr = y_2 */

    xorl    %r11d, %r11d            /* j = 0 */
.Lj_loop:
    cmpq    %rdi, %r11
    jge     .Lend_j

    /* s1 += A[i*n+j] * y1[j] */
    movsd   (%r12), %xmm2
    movsd   (%r14), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    /* s2 += A[j*n+i] * y2[j] */
    movsd   (%r13), %xmm2
    movsd   (%r15), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    /* advance pointers */
    addq    $8, %r12                /* next column of current row */
    addq    %rbp, %r13              /* next row of current column */
    addq    $8, %r14
    addq    $8, %r15

    incq    %r11
    jmp     .Lj_loop
.Lend_j:

    /* x1[i] += s1 */
    movsd   (%rsi), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)

    /* x2[i] += s2 */
    movsd   (%rdx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)

    /* advance x1 and x2 pointers */
    addq    $8, %rsi
    addq    $8, %rdx

    /* row_ptr and col_ptr already point to next row/column */
    incq    %r10
    jmp     .Li_loop
.Ldone:

    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
