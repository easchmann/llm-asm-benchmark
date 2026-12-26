/* mvt.S - implement mvt function */
    .text
    .globl mvt
    .type mvt, @function

/* 
   void mvt(long n, double *x1, double *x2, const double *y_1, 
            const double *y_2, const double *A)
   - Compute x1[i] += sum_j A[i*n + j] * y_1[j]
   - Compute x2[i] += sum_j A[j*n + i] * y_2[j]
   - n in rdi, pointers in rsi (x1), rdx (x2), rcx (y_1), r8 (y_2), r9 (A)
*/

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* align stack */

    movq    %rdi, %r10              /* n */
    movq    %rsi, %r11              /* x1 */
    movq    %rdx, %r12              /* x2 */
    movq    %rcx, %r13              /* y_1 */
    movq    %r8,  %r14              /* y_2 */
    movq    %r9,  %r15              /* A */

    /* Check n >= 1 */
    testq   %r10, %r10
    jle     .Ldone

    /* ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ---- */
    xorl    %ebx, %ebx              /* i = 0 */
.Lloop1_i:
    movq    %rbx, %rax              /* i */
    imulq   %r10, %rax              /* i*n */
    leaq    (%r15,%rax,8), %r8      /* row_ptr = A + i*n (in double units) */
    movsd   (%r11,%rbx,8), %xmm0   /* xmm0 = x1[i] */
    
    xorl    %ecx, %ecx              /* j = 0 */
.Lloop1_j:
    movsd   (%r8,%rcx,8), %xmm1    /* A[i*n + j] */
    mulsd   (%r13,%rcx,8), %xmm1   /* * y_1[j] */
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Lloop1_j

    movsd   %xmm0, (%r11,%rbx,8)    /* store back to x1[i] */
    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lloop1_i

    /* ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ---- */
    xorl    %ebx, %ebx              /* i = 0 */
.Lloop2_i:
    movsd   (%r12,%rbx,8), %xmm0   /* xmm0 = x2[i] */
    
    xorl    %ecx, %ecx              /* j = 0 */
.Lloop2_j:
    movq    %rcx, %rax              /* j */
    imulq   %r10, %rax              /* j*n */
    addq    %rbx, %rax              /* j*n + i */
    movsd   (%r15,%rax,8), %xmm1    /* A[j*n + i] */
    mulsd   (%r14,%rcx,8), %xmm1   /* * y_2[j] */
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Lloop2_j

    movsd   %xmm0, (%r12,%rbx,8)    /* store back to x2[i] */
    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lloop2_i

.Ldone:
    subq    $-8, %rsp               /* dummy to keep stack aligned (not needed) */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
