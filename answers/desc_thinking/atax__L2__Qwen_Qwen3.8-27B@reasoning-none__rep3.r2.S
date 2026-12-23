/* atax - compute y = A^T (A x) */
/* A is m x n row-major, x length n, y length n, tmp length m */
/* System V x86-64 calling convention */
/* args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp */

.text
.globl atax
.type atax, @function

atax:
    /* Save callee-saved registers we will use: rbx, r12-r15 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r9

    movq    %rdi, %r10          /* r10 = m */
    movq    %rsi, %r11          /* r11 = n */
    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = x */
    movq    %r8,  %r14          /* r14 = y */
    movq    %r9,  %r15          /* r15 = tmp */

    /* tmp = A * x */
    /* tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j] */
    movq    $0, %rax            /* i = 0 */
.Ltmp_loop:
    cmpq    %r10, %rax
    jge     .Ltmp_done

    /* For row i, compute sum = 0; for j=0..n-1: sum += A[i*n+j] * x[j] */
    movq    $0, %rcx            /* j = 0 */
    pxor    %xmm0, %xmm0        /* sum = 0 */

.Ltmp_inner:
    cmpq    %r11, %rcx
    jge     .Ltmp_inner_done

    /* A[i*n + j] is at A + (i*n + j) * 8 */
    movq    %r11, %rdx
    imulq   %rax, %rdx          /* rdx = i * n */
    addq    %rcx, %rdx          /* rdx = i*n + j */
    leaq    (%r12,%rdx,8), %rbx  /* rbx = &A[i*n+j] */
    movapd  (%rbx), %xmm2        /* xmm2 = A[i*n+j] */
    movapd  (%r13,%rcx,8), %xmm3  /* xmm3 = x[j] */
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    incq    %rcx
    jmp     .Ltmp_inner

.Ltmp_inner_done:
    /* xmm0 = sum of A[i*n+j] * x[j] for all j */
    /* Extract the low double */
    movlpd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Ltmp_loop

.Ltmp_done:
    /* Now compute y = A^T * tmp */
    /* y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i] */
    /* For each column j, compute dot product of column j of A with tmp */
    movq    $0, %rax            /* j = 0 */
.Ly_loop:
    cmpq    %r11, %rax
    jge     .Ly_done

    /* For column j, sum = 0; for i=0..m-1: sum += A[i*n + j] * tmp[i] */
    pxor    %xmm0, %xmm0
    movq    $0, %rcx            /* i = 0 */

.Ly_inner:
    cmpq    %r10, %rcx
    jge     .Ly_inner_done

    /* A[rcx*n + rax] is at A + (rcx*n + rax) * 8 */
    movq    %r11, %rdx
    imulq   %rcx, %rdx          /* rdx = i * n */
    addq    %rax, %rdx          /* rdx = i*n + j */
    leaq    (%r12,%rdx,8), %rbx  /* rbx = &A[i*n+j] */
    movapd  (%rbx), %xmm2        /* xmm2 = A[i*n+j] */
    movapd  (%r15,%rcx,8), %xmm3  /* xmm3 = tmp[i] */
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    incq    %rcx
    jmp     .Ly_inner

.Ly_inner_done:
    movlpd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .Ly_loop

.Ly_done:
    /* Restore callee-saved registers */
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
