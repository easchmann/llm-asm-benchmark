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

    /* Precompute n-1 for loop bounds */
    movq    %r13, %rbx
    subq    $1, %rbx            /* rbx = n-1 */

    /* Outer loop over tsteps */
    xorl    %eax, %eax          /* tstep counter */
.Ltstep:
    cmpq    %r12, %rax
    jge     .Ldone

    /* ===== From A to B ===== */
    movq    $1, %rcx            /* i = 1 */
.Li_loop_AB:
    cmpq    %rbx, %rcx
    jge     .Lfrom_done

    /* Row i base addresses */
    movq    %rcx, %r8
    imulq   %r13, %r8
    leaq    (%r14,%r8,8), %r9   /* &A[i][0] */
    leaq    (%r15,%r8,8), %r10  /* &B[i][0] */

    movq    $1, %r11            /* j = 1 */
.Lj_loop_AB:
    cmpq    %rbx, %r11
    jge     .Lnext_row_AB

    /* Load center and neighbors from A */
    movsd   (%r9,%r11,8), %xmm0    /* center */
    movsd   -8(%r9,%r11,8), %xmm1  /* left */
    movsd   8(%r9,%r11,8), %xmm2   /* right */
    
    /* Up: row i-1 */
    movq    %rcx, %rax
    decq    %rax
    imulq   %r13, %rax
    movsd   (%r14,%rax,8), %xmm3
    addq    %r11, %rax
    movsd   (%r14,%rax,8), %xmm3

    /* Down: row i+1 */
    movq    %rcx, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movsd   (%r14,%rax,8), %xmm4

    /* Sum and scale */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%r10,%r11,8)   /* store to B[i][j] */

    incq    %r11
    jmp     .Lj_loop_AB

.Lnext_row_AB:
    incq    %rcx
    jmp     .Li_loop_AB

.Lfrom_done:

    /* ===== From B to A ===== */
    movq    $1, %rcx            /* i = 1 */
.Li_loop_BA:
    cmpq    %rbx, %rcx
    jge     .Lto_done

    /* Row i base addresses */
    movq    %rcx, %r8
    imulq   %r13, %r8
    leaq    (%r14,%r8,8), %r9   /* &A[i][0] */
    leaq    (%r15,%r8,8), %r10  /* &B[i][0] */

    movq    $1, %r11            /* j = 1 */
.Lj_loop_BA:
    cmpq    %rbx, %r11
    jge     .Lnext_row_BA

    /* Load center and neighbors from B */
    movsd   (%r10,%r11,8), %xmm0    /* center */
    movsd   -8(%r10,%r11,8), %xmm1  /* left */
    movsd   8(%r10,%r11,8), %xmm2   /* right */
    
    /* Up: row i-1 */
    movq    %rcx, %rax
    decq    %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movsd   (%r15,%rax,8), %xmm3

    /* Down: row i+1 */
    movq    %rcx, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movsd   (%r15,%rax,8), %xmm4

    /* Sum and scale */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%r9,%r11,8)    /* store to A[i][j] */

    incq    %r11
    jmp     .Lj_loop_BA

.Lnext_row_BA:
    incq    %rcx
    jmp     .Li_loop_BA

.Lto_done:
    incq    %rax                  /* increment tstep counter */
    jmp     .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lf20:
    .double 0.2

    .size jacobi2d, .-jacobi2d
