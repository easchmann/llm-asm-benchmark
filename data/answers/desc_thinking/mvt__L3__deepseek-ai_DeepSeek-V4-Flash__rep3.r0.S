/* mvt.S - x86-64 implementation of mvt */
.text
.globl mvt
.type mvt, @function

/* 
   void mvt(long n, double *x1, double *x2, 
            const double *y_1, const double *y_2, const double *A)
   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
*/
mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* n in rdi, x1 in rsi, x2 in rdx */
    /* y_1 in rcx, y_2 in r8, A in r9 */
    
    /* Save working registers */
    movq %rdi, %r14        /* n */
    movq %rsi, %r15        /* x1 base */
    movq %rdx, %r12        /* x2 base */
    movq %rcx, %r13        /* y_1 base */
    movq %r8, %rbx         /* y_2 base */
    movq %r9, %rbp         /* A base */

    /* 
       Compute x1 = A * y_1 + x1
       for i in 0..n-1:
           sum = 0
           for j in 0..n-1:
               sum += A[i*n + j] * y_1[j]
           x1[i] += sum
    */

    xorl %ecx, %ecx        /* i = 0 */
.L1_outer:
    cmpq %r14, %rcx
    jge .L1_done

    /* load x1[i] into xmm0 (later add) */
    movslq %ecx, %rax
    leaq (%r15,%rax,8), %r10  /* &x1[i] */
    movsd (%r10), %xmm0

    /* sum in xmm1 = 0.0 */
    xorpd %xmm1, %xmm1

    /* compute A row i * y_1 */
    xorl %esi, %esi        /* j = 0 */
    /* row offset = i*n */
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %r11  /* &A[i*n] */

.L1_inner:
    cmpq %r14, %rsi
    jge .L1_inner_done

    /* load A[i*n + j] */
    movslq %esi, %rdx
    movsd (%r11,%rdx,8), %xmm2

    /* load y_1[j] */
    movsd (%r13,%rdx,8), %xmm3

    /* multiply and add */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rsi
    jmp .L1_inner
.L1_inner_done:

    /* x1[i] += sum */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10)

    incq %rcx
    jmp .L1_outer
.L1_done:

    /* 
       Now compute x2 = A^T * y_2 + x2
       for i in 0..n-1:
           sum = 0
           for j in 0..n-1:
               sum += A[j*n + i] * y_2[j]
           x2[i] += sum
    */

    xorl %ecx, %ecx        /* i = 0 */
.L2_outer:
    cmpq %r14, %rcx
    jge .L2_done

    /* load x2[i] */
    movslq %ecx, %rax
    leaq (%r12,%rax,8), %r10  /* &x2[i] */
    movsd (%r10), %xmm0

    /* sum = 0 */
    xorpd %xmm1, %xmm1

    /* compute A^T row i: for j, element is A[j*n + i] */
    xorl %esi, %esi        /* j = 0 */

.L2_inner:
    cmpq %r14, %rsi
    jge .L2_inner_done

    /* offset = j*n + i */
    movq %rsi, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    leaq (%rbp,%rax,8), %r11  /* &A[j*n + i] */

    movsd (%r11), %xmm2     /* A[j*n + i] */

    /* y_2[j] */
    movslq %esi, %rdx
    movsd (%rbx,%rdx,8), %xmm3

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rsi
    jmp .L2_inner
.L2_inner_done:

    /* x2[i] += sum */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10)

    incq %rcx
    jmp .L2_outer
.L2_done:

    /* Restore and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mvt, .-mvt
