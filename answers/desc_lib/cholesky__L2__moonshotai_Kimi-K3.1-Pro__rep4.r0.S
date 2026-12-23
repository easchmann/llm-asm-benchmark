        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n */
        movq    %rsi, %r13              /* r13 = A */
        movq    %rdi, %r11
        shlq    $3, %r11                /* r11 = n * sizeof(double) */
        xorl    %r14d, %r14d            /* r14 = j */

.Louter:
        cmpq    %r12, %r14
        jge     .Lsuccess

        /* r15 = &A[j*n] */
        movq    %r14, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %r15

        /* d = A[j,j] - sum_{k<j} L[j,k]^2 */
        movsd   (%r15,%r14,8), %xmm0
        xorl    %ecx, %ecx
.Lpivot_dot:
        cmpq    %r14, %rcx
        jge     .Lpivot_ready
        movsd   (%r15,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Lpivot_dot

.Lpivot_ready:
        /* Fail unless d is strictly positive. */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lfailure

        sqrtsd  %xmm0, %xmm2
        movsd   %xmm2, (%r15,%r14,8)    /* L[j,j] */

        /* Compute column j below the diagonal. */
        leaq    1(%r14), %rbx           /* i = j + 1 */
        leaq    (%r15,%r11), %rbp       /* rbp = &A[i*n] */

.Lcolumn:
        cmpq    %r12, %rbx
        jge     .Lnext_column

        /* s = A[i,j] - sum_{k<j} L[i,k] * L[j,k] */
        movsd   (%rbp,%r14,8), %xmm0
        xorl    %ecx, %ecx
.Ldot:
        cmpq    %r14, %rcx
        jge     .Ldot_done
        movsd   (%rbp,%rcx,8), %xmm1
        mulsd   (%r15,%rcx,8), %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Ldot

.Ldot_done:
        divsd   %xmm2, %xmm0
        movsd   %xmm0, (%rbp,%r14,8)    /* L[i,j] */

        incq    %rbx
        addq    %r11, %rbp
        jmp     .Lcolumn

.Lnext_column:
        incq    %r14
        jmp     .Louter

.Lfailure:
        leaq    1(%r14), %rax           /* return j + 1 */
        jmp     .Lreturn

.Lsuccess:
        xorl    %eax, %eax

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
