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
    /* Using AVX2, process 4 elements at a time of i */
    xorl    %ecx, %ecx        /* i = 0 */
.Ls_loop:
    cmpq    %r10, %rcx
    jge     .Ls_done

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator for 4 s values */

    xorl    %eax, %eax        /* k = 0 */
.Ls_inner:
    cmpq    %r11, %rax
    jge     .Ls_inner_done

    /* load A[k*m + i .. i+3] (4 doubles) */
    movq    %rax, %rdx
    imulq   %r10, %rdx         /* rdx = k*m */
    addq    %rcx, %rdx         /* rdx = k*m + i */
    shlq    $3, %rdx           /* byte offset */
    addq    %rbx, %rdx
    vmovupd (%rdx), %ymm1

    /* broadcast r[k] */
    vmovsd  (%r15,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* accumulate */
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rax
    jmp     .Ls_inner

.Ls_inner_done:
    /* store result for i..i+3 */
    vmovupd %ymm0, (%r12,%rcx,8)

    addq    $4, %rcx
    jmp     .Ls_loop

.Ls_done:

    /* Compute q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i] for j=0..n-1 */
    xorl    %ecx, %ecx        /* j = 0 */
.Lq_loop:
    cmpq    %r11, %rcx
    jge     .Lq_done

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator for 4 q values */

    xorl    %eax, %eax        /* i = 0 */
.Lq_inner:
    cmpq    %r10, %rax
    jge     .Lq_inner_done

    /* load A[j*m + i .. i+3] (4 doubles) */
    movq    %rcx, %rdx
    imulq   %r10, %rdx         /* rdx = j*m */
    addq    %rax, %rdx         /* rdx = j*m + i */
    shlq    $3, %rdx
    addq    %rbx, %rdx
    vmovupd (%rdx), %ymm1

    /* load p[i..i+3] */
    vmovupd (%r14,%rax,8), %ymm3

    /* accumulate: q[j]*= A * p */
    vfmadd231pd %ymm1, %ymm3, %ymm0

    addq    $4, %rax
    jmp     .Lq_inner

.Lq_inner_done:
    /* We have 4 q values, but they are for consecutive j? No!
       This is wrong. q[j] is scalar; we need to compute separately for each j.
       Correct approach: for each j, loop i, accumulate scalar q.
       So this inner loop is incorrect. We'll rewrite: */

    /* Since we need separate q per j, use a different approach: */
    /* We'll do scalar q computation */
    /* We'll re-enter with fresh j */
    movq    %rcx, %rsi
    vxorpd  %xmm4, %xmm4, %xmm4   /* scalar sum */
    xorl    %eax, %eax
.Lq_scalar:
    cmpq    %r10, %rax
    jge     .Lq_scalar_done
    movq    %rsi, %rdx
    imulq   %r10, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm1
    movsd   (%r14,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm4
    incq    %rax
    jmp     .Lq_scalar
.Lq_scalar_done:
    movsd   %xmm4, (%r13,%rsi,8)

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
