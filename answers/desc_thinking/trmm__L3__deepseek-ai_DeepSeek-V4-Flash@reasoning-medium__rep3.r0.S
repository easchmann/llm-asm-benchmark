/* trmm: B = alpha * A^T * B
   A: m x m unit lower triangular, diagonal ignored
   B: m x n, overwritten
   AT&T syntax, x86-64, System V */
    .text
    .globl trmm
    .type trmm, @function
trmm:
    /* save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* store alpha in stack for easy broadcasting */
    subq    $8, %rsp
    vmovsd  %xmm0, (%rsp)

    /* save arguments into callee-saved registers */
    movq    %rdi, %r15          /* m */
    movq    %rsi, %r14          /* n */
    movq    %rcx, %r13          /* A */
    movq    %r8,  %r12          /* B */

    xorq    %rbx, %rbx          /* i = 0 */
    jmp     .Ltest_i

.Lloop_i:
    xorq    %r9, %r9            /* j = 0 */

    /* main loop over 4 columns at a time */
    movq    %r14, %rax
    subq    $4, %rax            /* n-4 */
    jmp     .Ltest_j4

.Lloop_j4:
    /* acc = B[i][j..j+3] */
    movq    %r14, %rax
    imulq   %rbx, %rax          /* i*n */
    addq    %r9, %rax           /* i*n + j */
    leaq    (%r12,%rax,8), %r10 /* r10 = &B[i][j] */
    vmovupd (%r10), %ymm0

    /* ptr_A = &A[(i+1)*m + i] */
    leaq    1(%rbx), %rax       /* i+1 */
    imulq   %r15, %rax          /* (i+1)*m */
    addq    %rbx, %rax          /* + i */
    leaq    (%r13,%rax,8), %r11

    /* ptr_Bk = &B[(i+1)*n + j] */
    movq    %r14, %rax
    leaq    1(%rbx), %rcx       /* i+1 */
    imulq   %r14, %rcx          /* (i+1)*n */
    addq    %r9, %rcx           /* + j */
    leaq    (%r12,%rcx,8), %rcx

    /* k = i+1 */
    leaq    1(%rbx), %rbp
    jmp     .Ltest_k4

.Lloop_k4:
    vbroadcastsd (%r11), %ymm1   /* broadcast a = A[k][i] */
    vmovupd        (%rcx), %ymm2 /* b = B[k][j..j+3] */
    vfmadd231pd    %ymm1, %ymm2, %ymm0  /* ymm0 += a * b */

    /* advance ptr_A by m*8 */
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %r11

    /* advance ptr_Bk by n*8 */
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rcx

    incq    %rbp
.Ltest_k4:
    cmpq    %r15, %rbp
    jl      .Lloop_k4

    /* scale by alpha and store */
    vbroadcastsd (%rsp), %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)

    addq    $4, %r9
.Ltest_j4:
    movq    %r14, %rax
    subq    $4, %rax
    cmpq    %rax, %r9
    jle     .Lloop_j4

    /* handle remaining columns (tail) */
    jmp     .Ltest_j_scalar

.Lloop_j_scalar:
    /* scalar code for one column j */
    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    leaq    (%r12,%rax,8), %r10 /* &B[i][j] */
    movsd   (%r10), %xmm0        /* acc = B[i][j] */

    /* ptr_A = &A[(i+1)*m + i] */
    leaq    1(%rbx), %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r11

    /* ptr_Bk = &B[(i+1)*n + j] */
    movq    %r14, %rax
    leaq    1(%rbx), %rcx
    imulq   %r14, %rcx
    addq    %r9, %rcx
    leaq    (%r12,%rcx,8), %rcx

    /* k = i+1 */
    leaq    1(%rbx), %rbp
    jmp     .Ltest_k_scalar

.Lloop_k_scalar:
    movsd   (%r11), %xmm1        /* a = A[k][i] */
    movsd   (%rcx), %xmm2        /* b = B[k][j] */
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    /* advance ptr_A by m*8 */
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %r11

    /* advance ptr_Bk by n*8 */
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rcx

    incq    %rbp
.Ltest_k_scalar:
    cmpq    %r15, %rbp
    jl      .Lloop_k_scalar

    /* scale by alpha and store */
    mulsd   (%rsp), %xmm0
    movsd   %xmm0, (%r10)

    incq    %r9
.Ltest_j_scalar:
    cmpq    %r14, %r9
    jl      .Lloop_j_scalar

    /* next i */
    incq    %rbx
.Ltest_i:
    cmpq    %r15, %rbx
    jl      .Lloop_i

    /* restore stack and registers */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
