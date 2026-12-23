/* cholesky.S - x86-64 AT&T syntax */
.globl cholesky
.type cholesky, @function

/* 
   long cholesky(long n, double *A)
   - n in %rdi, A in %rsi
   - returns failure index or 0 on success
*/
cholesky:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          /* alignment */

    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* A */

    xorl %r14d, %r14d      /* k = 0 */

.Louter:
    cmpq %r12, %r14
    jge .Lsuccess

    /* compute L[k][k] = sqrt(A[k][k] - sum_{p<k} L[k][p]^2) */
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r15   /* row k base */

    movsd (%r15,%r14,8), %xmm0 /* A[k][k] */
    xorl %r10d, %r10d          /* p = 0 */
    xorpd %xmm1, %xmm1        /* sum = 0 */
.Lsum_diag:
    cmpq %r14, %r10
    jge .Ldiag_done
    movq %r14, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd (%r13,%rax,8), %xmm2   /* A[k][p] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    incq %r10
    jmp .Lsum_diag

.Ldiag_done:
    subsd %xmm1, %xmm0
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .Lfail_diag            /* not positive */

    sqrtsd %xmm0, %xmm3
    movsd %xmm3, (%r15,%r14,8)  /* L[k][k] */

    /* for i = k+1 .. n-1: L[i][k] = (A[i][k] - sum_{p<k} L[i][p]*L[k][p]) / L[k][k] */
    movq %r14, %r11
    incq %r11                  /* i = k+1 */

.Lrow_loop:
    cmpq %r12, %r11
    jge .Lnext_k

    /* compute sum_{p<k} L[i][p]*L[k][p] */
    xorl %r10d, %r10d
    xorpd %xmm4, %xmm4
.Lsum_off:
    cmpq %r14, %r10
    jge .Loff_done
    /* L[i][p] = A[i*n + p] */
    movq %r11, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd (%r13,%rax,8), %xmm5
    /* L[k][p] = A[k*n + p] */
    movq %r14, %rcx
    imulq %r12, %rcx
    addq %r10, %rcx
    movsd (%r13,%rcx,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    incq %r10
    jmp .Lsum_off

.Loff_done:
    /* A[i][k] = A[i*n + k]  */
    movq %r11, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movsd (%r13,%rax,8), %xmm7
    subsd %xmm4, %xmm7
    /* divide by L[k][k] */
    movsd (%r15,%r14,8), %xmm8
    divsd %xmm8, %xmm7
    /* store back A[i][k] */
    movsd %xmm7, (%r13,%rax,8)

    incq %r11
    jmp .Lrow_loop

.Lnext_k:
    incq %r14
    jmp .Louter

.Lsuccess:
    xorl %eax, %eax
    jmp .Ldone

.Lfail_diag:
    /* return k+1 */
    leaq 1(%r14), %rax
.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size cholesky, .-cholesky
.section .note.GNU-stack,"",@progbits
