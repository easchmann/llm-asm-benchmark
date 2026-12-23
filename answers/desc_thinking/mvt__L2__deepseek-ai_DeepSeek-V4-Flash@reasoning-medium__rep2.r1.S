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

    /* rbp = n * 8 (stride for column pointers) */
    movq    %rdi, %rbp
    shlq    $3, %rbp

    /* row_ptr = A, col_base = A (points to current column start) */
    movq    %r9, %r12               /* row_ptr: next row element */
    movq    %r9, %r13               /* col_base: next column start */

    xorl    %r10d, %r10d            /* i = 0 */
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    /* Set y1_ptr = y_1, y2_ptr = y_2 for current i */
    movq    %rcx, %r14
    movq    %r8, %r15

    /* s1 = s2 = 0 */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    /* col_j = col_base (address of A[0*n + i] = A[i]) */
    movq    %r13, %rbx

    xorl    %r11d, %r11d            /* j = 0 */
.Lj_loop:
    cmpq    %rdi, %r11
    jge     .Lend_j

    /* s1 += A[i*n + j] * y1[j] */
    movsd   (%r12), %xmm2
    movsd   (%r14), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    /* s2 += A[j*n + i] * y2[j] */
    movsd   (%rbx), %xmm2
    movsd   (%r15), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    /* advance pointers: row_ptr++, col_j += n*8, y1_ptr++, y2_ptr++ */
    addq    $8, %r12
    addq    %rbp, %rbx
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

    /* advance x1, x2 */
    addq    $8, %rsi
    addq    $8, %rdx

    /* row_ptr already points to start of next row (A + (i+1)*n*8) */
    /* advance col_base to next column */
    addq    $8, %r13

    incq    %r10
    jmp     .Li_loop
.Ldone:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
