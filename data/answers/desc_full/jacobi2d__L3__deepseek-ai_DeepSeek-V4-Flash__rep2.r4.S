    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   tsteps: %rdi
 *   n:      %rsi
 *   A:      %rdx
 *   B:      %rcx
 *
 * Row-major: A[i*n + j]
 * Only interior elements (1 <= i,j <= n-2) are updated.
 * Border rows/columns remain unchanged.
 */
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Load constant 0.2 */
    movsd   .Lf20(%rip), %xmm15

    /* tstep counter = 0 */
    xorl    %ebx, %ebx

.Ltstep:
    cmpq    %r12, %rbx          /* while (tstep < tsteps) */
    jge     .Ldone

    /* ===== From A to B ===== */
    movq    $1, %r8             /* i = 1 */
.Li_loop_AB:
    /* Check i < n-1 */
    movq    %r13, %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .Lfrom_done

    /* Row i base addresses */
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%r14,%r9,8), %r10  /* &A[i][0] */
    leaq    (%r15,%r9,8), %r11  /* &B[i][0] */

    movq    $1, %rcx            /* j = 1 */
.Lj_loop_AB:
    /* Check j < n-1 */
    movq    %r13, %rax
    subq    $1, %rax
    cmpq    %rax, %rcx
    jge     .Lnext_row_AB

    /* Load center and neighbors from A */
    movsd   (%r10,%rcx,8), %xmm0    /* center A[i][j] */
    movsd   -8(%r10,%rcx,8), %xmm1  /* left   A[i][j-1] */
    movsd   8(%r10,%rcx,8), %xmm2   /* right  A[i][j+1] */

    /* Up: A[i-1][j] */
    movq    %r8, %rax
    decq    %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm3

    /* Down: A[i+1][j] */
    movq    %r8, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm4

    /* Sum and scale */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    /* Store to B[i][j] */
    movsd   %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lj_loop_AB

.Lnext_row_AB:
    incq    %r8
    jmp     .Li_loop_AB

.Lfrom_done:

    /* ===== From B to A ===== */
    movq    $1, %r8             /* i = 1 */
.Li_loop_BA:
    /* Check i < n-1 */
    movq    %r13, %rax
    subq    $1, %rax
    cmpq    %rax, %r8
    jge     .Lto_done

    /* Row i base addresses */
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%r14,%r9,8), %r10  /* &A[i][0] */
    leaq    (%r15,%r9,8), %r11  /* &B[i][0] */

    movq    $1, %rcx            /* j = 1 */
.Lj_loop_BA:
    /* Check j < n-1 */
    movq    %r13, %rax
    subq    $1, %rax
    cmpq    %rax, %rcx
    jge     .Lnext_row_BA

    /* Load center and neighbors from B */
    movsd   (%r11,%rcx,8), %xmm0    /* center B[i][j] */
    movsd   -8(%r11,%rcx,8), %xmm1  /* left   B[i][j-1] */
    movsd   8(%r11,%rcx,8), %xmm2   /* right  B[i][j+1] */

    /* Up: B[i-1][j] */
    movq    %r8, %rax
    decq    %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%r15,%rax,8), %xmm3

    /* Down: B[i+1][j] */
    movq    %r8, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%r15,%rax,8), %xmm4

    /* Sum and scale */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    /* Store to A[i][j] */
    movsd   %xmm0, (%r10,%rcx,8)

    incq    %rcx
    jmp     .Lj_loop_BA

.Lnext_row_BA:
    incq    %r8
    jmp     .Li_loop_BA

.Lto_done:
    incq    %rbx                /* tstep++ */
    jmp     .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.Lf20:
    .double 0.2
