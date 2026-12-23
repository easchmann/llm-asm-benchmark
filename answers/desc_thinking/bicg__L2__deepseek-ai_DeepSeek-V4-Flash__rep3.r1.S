/* bicg: s = A^T r, q = A p */
/* void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) */
/* System V AMD64: m = rdi, n = rsi, A = rdx, s = rcx, q = r8, p = r9, r = stack */

    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          /* align stack */

    /* Save arguments */
    movq    %rdi, %r10        /* m */
    movq    %rsi, %r11        /* n */
    movq    %rdx, %rbx        /* A */
    movq    %rcx, %r12        /* s */
    movq    %r8,  %r13        /* q */
    movq    %r9,  %r14        /* p */
    movq    16(%rbp), %r15    /* r */

    /* Compute s[i] = sum_{k=0}^{n-1} A[k*m + i] * r[k] for i=0..m-1 */
    /* Scalar approach for s to avoid boundary issues */
    xorl    %ecx, %ecx        /* i = 0 */
.Ls_loop:
    cmpq    %r10, %rcx
    jge     .Ls_done

    vxorpd  %xmm0, %xmm0, %xmm0   /* scalar sum */

    xorl    %eax, %eax        /* k = 0 */
.Ls_inner:
    cmpq    %r11, %rax
    jge     .Ls_inner_done

    /* A[k*m + i] */
    movq    %rax, %rdx
    imulq   %r10, %rdx         /* rdx = k*m */
    addq    %rcx, %rdx         /* rdx = k*m + i */
    shlq    $3, %rdx           /* byte offset */
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm1

    /* r[k] */
    movsd   (%r15,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Ls_inner

.Ls_inner_done:
    movsd   %xmm0, (%r12,%rcx,8)

    incq    %rcx
    jmp     .Ls_loop

.Ls_done:

    /* Compute q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i] for j=0..n-1 */
    xorl    %ecx, %ecx        /* j = 0 */
.Lq_loop:
    cmpq    %r11, %rcx
    jge     .Lq_done

    vxorpd  %xmm4, %xmm4, %xmm4   /* scalar sum */

    xorl    %eax, %eax        /* i = 0 */
.Lq_inner:
    cmpq    %r10, %rax
    jge     .Lq_inner_done

    /* A[j*m + i] */
    movq    %rcx, %rdx
    imulq   %r10, %rdx         /* rdx = j*m */
    addq    %rax, %rdx         /* rdx = j*m + i */
    shlq    $3, %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm1

    /* p[i] */
    movsd   (%r14,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm4

    incq    %rax
    jmp     .Lq_inner

.Lq_inner_done:
    movsd   %xmm4, (%r13,%rcx,8)

    incq    %rcx
    jmp     .Lq_loop

.Lq_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
