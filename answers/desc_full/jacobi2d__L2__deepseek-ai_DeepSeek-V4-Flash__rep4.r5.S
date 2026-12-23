    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save parameters */
    mov     %rdi, %r12          /* tsteps */
    mov     %rsi, %r13          /* n */
    mov     %rdx, %r14          /* A */
    mov     %rcx, %r15          /* B */

    /* Stencil constant 0.2 */
    movsd   .Ldouble_const(%rip), %xmm15

    /* Interior loop bounds: i from 1 to n-2, j from 1 to n-2 */
    mov     %r13, %rax
    sub     $2, %rax            /* n-2 */
    mov     %rax, %r10          /* inner limit = n-2 */

    /* Outer loop over tsteps */
    test    %r12, %r12
    jle     .Lend

.Ltstep_loop:
    /* === Phase 1: Compute B from A === */
    mov     $1, %r8             /* i = 1 */
.Li_loop_A_to_B:
    cmp     %r10, %r8
    jg      .Ldone_A_to_B

    /* Row offsets in bytes */
    mov     %r8, %rax
    imul    %r13, %rax          /* i*n */
    lea     (%r14,%rax,8), %rcx /* &A[i][0] */
    lea     (%r15,%rax,8), %rbx /* &B[i][0] */

    mov     $1, %r9             /* j = 1 */
.Lj_loop_A_to_B:
    cmp     %r10, %r9
    jg      .Lnext_i_A_to_B

    /* A[i][j] */
    movsd   (%rcx,%r9,8), %xmm0
    /* A[i][j-1] */
    movsd   -8(%rcx,%r9,8), %xmm1
    /* A[i][j+1] */
    movsd   8(%rcx,%r9,8), %xmm2

    /* A[i-1][j] */
    mov     %r8, %rax
    dec     %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rax
    movsd   (%rax,%r9,8), %xmm3

    /* A[i+1][j] */
    mov     %r8, %rax
    inc     %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rax
    movsd   (%rax,%r9,8), %xmm4

    /* B[i][j] = 0.2 * sum */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbx,%r9,8)

    inc     %r9
    jmp     .Lj_loop_A_to_B

.Lnext_i_A_to_B:
    inc     %r8
    jmp     .Li_loop_A_to_B

.Ldone_A_to_B:

    /* === Phase 2: Compute A from B === */
    mov     $1, %r8             /* i = 1 */
.Li_loop_B_to_A:
    cmp     %r10, %r8
    jg      .Ldone_B_to_A

    /* Row offsets in bytes */
    mov     %r8, %rax
    imul    %r13, %rax          /* i*n */
    lea     (%r15,%rax,8), %rcx /* &B[i][0] */
    lea     (%r14,%rax,8), %rbx /* &A[i][0] */

    mov     $1, %r9             /* j = 1 */
.Lj_loop_B_to_A:
    cmp     %r10, %r9
    jg      .Lnext_i_B_to_A

    /* B[i][j] */
    movsd   (%rcx,%r9,8), %xmm0
    /* B[i][j-1] */
    movsd   -8(%rcx,%r9,8), %xmm1
    /* B[i][j+1] */
    movsd   8(%rcx,%r9,8), %xmm2

    /* B[i-1][j] */
    mov     %r8, %rax
    dec     %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rax
    movsd   (%rax,%r9,8), %xmm3

    /* B[i+1][j] */
    mov     %r8, %rax
    inc     %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rax
    movsd   (%rax,%r9,8), %xmm4

    /* A[i][j] = 0.2 * sum */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rbx,%r9,8)

    inc     %r9
    jmp     .Lj_loop_B_to_A

.Lnext_i_B_to_A:
    inc     %r8
    jmp     .Li_loop_B_to_A

.Ldone_B_to_A:

    dec     %r12
    test    %r12, %r12
    jg      .Ltstep_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Ldouble_const:
    .double 0.2

.Lend_func:
    .size jacobi2d, .Lend_func - jacobi2d
