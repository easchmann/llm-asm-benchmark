/* gemver.S */
.globl gemver

.text

/* 
void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
*/

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Arguments:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       16(%rbp) = w
       24(%rbp) = x
       32(%rbp) = y
       40(%rbp) = z
    */

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* A */
    movq    %rdx, %r13        /* u1 */
    movq    %rcx, %r12        /* v1 */
    movq    %r8,  %rbx        /* u2 */
    movq    %r9,  %r10        /* v2 */
    movq    16(%rbp), %r9     /* w */
    movq    24(%rbp), %r8     /* x */
    movq    32(%rbp), %rcx    /* y */
    movq    40(%rbp), %rdx    /* z */

    /* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movq    %r15, %rax
    imulq   %r15, %rax        /* n*n */
    xorl    %ecx, %ecx        /* index = 0 */
.Lloop1:
    cmpq    %rax, %rcx
    jge     .Lend1

    /* compute i and j from index */
    movq    %rcx, %rsi
    xorq    %rdx, %rdx
    divq    %r15              /* rax = i, rdx = j */

    movq    %rax, %rdi        /* i */
    movq    %rdx, %rsi        /* j */

    /* u1[i] * v1[j] + u2[i] * v2[j] */
    movsd   (%r13,%rdi,8), %xmm2
    mulsd   (%r12,%rsi,8), %xmm2
    movsd   (%rbx,%rdi,8), %xmm3
    mulsd   (%r10,%rsi,8), %xmm3
    addsd   %xmm3, %xmm2

    /* A[i*n + j] += ... */
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    movsd   (%r14,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14,%rax,8)

    incq    %rcx
    jmp     .Lloop1
.Lend1:

    /* Step 2: x[i] += beta * sum_j A[j][i] * y[j] */
    xorq    %rdi, %rdi        /* i = 0 */
.Lloop2i:
    cmpq    %r15, %rdi
    jge     .Lend2

    xorpd   %xmm4, %xmm4      /* sum = 0 */
    xorq    %rsi, %rsi        /* j = 0 */
.Lloop2j:
    cmpq    %r15, %rsi
    jge     .Lend2j

    /* A[j*n + i] */
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    movsd   (%r14,%rax,8), %xmm5
    mulsd   (%rcx,%rsi,8), %xmm5    /* y[j] */
    addsd   %xmm5, %xmm4
    incq    %rsi
    jmp     .Lloop2j
.Lend2j:
    /* sum * beta */
    mulsd   %xmm1, %xmm4
    /* add to x[i] */
    movsd   (%r8,%rdi,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%rdi,8)

    incq    %rdi
    jmp     .Lloop2i
.Lend2:

    /* Step 3: x[i] += z[i] */
    xorq    %rdi, %rdi
.Lloop3:
    cmpq    %r15, %rdi
    jge     .Lend3
    movsd   (%r8,%rdi,8), %xmm5
    addsd   (%rdx,%rdi,8), %xmm5
    movsd   %xmm5, (%r8,%rdi,8)
    incq    %rdi
    jmp     .Lloop3
.Lend3:

    /* Step 4: w[i] += alpha * sum_j A[i][j] * x[j] */
    xorq    %rdi, %rdi        /* i = 0 */
.Lloop4i:
    cmpq    %r15, %rdi
    jge     .Lend4

    xorpd   %xmm6, %xmm6      /* sum = 0 */
    xorq    %rsi, %rsi        /* j = 0 */
.Lloop4j:
    cmpq    %r15, %rsi
    jge     .Lend4j

    /* A[i*n + j] */
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    movsd   (%r14,%rax,8), %xmm7
    mulsd   (%r8,%rsi,8), %xmm7    /* x[j] */
    addsd   %xmm7, %xmm6
    incq    %rsi
    jmp     .Lloop4j
.Lend4j:
    /* sum * alpha */
    mulsd   %xmm0, %xmm6
    /* add to w[i] */
    movsd   (%r9,%rdi,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9,%rdi,8)

    incq    %rdi
    jmp     .Lloop4i
.Lend4:

    /* epilogue */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
