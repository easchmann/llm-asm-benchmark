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
 */
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save args to callee-saved regs */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Constants */
    movsd   .Lf20(%rip), %xmm15 /* 0.2 */

    /* Loop over tsteps */
    movq    $0, %rbx
.Ltstep_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* From A -> B */
    movq    $1, %rcx            /* i = 1 */
.Li_loop_AB:
    movq    %r13, %rax
    subq    $1, %rax            /* n-1 */
    cmpq    %rax, %rcx
    jge     .Lfrom_done

    /* Base pointers for row i */
    movq    %rcx, %r8
    imulq   %r13, %r8
    leaq    (%r14,%r8,8), %r9   /* &A[i][0] */
    leaq    (%r15,%r8,8), %r10  /* &B[i][0] */

    /* j = 1 */
    movq    $1, %r11

.Lj_loop_AB:
    cmpq    %r13, %r11
    subq    $1, %rsi            /* n-1 */
    cmpq    %rsi, %r11
    jge     .Lnext_row_AB

    /* Load center */
    movsd   (%r9,%r11,8), %xmm0
    /* left */
    movsd   -8(%r9,%r11,8), %xmm1
    /* right */
    movsd   8(%r9,%r11,8), %xmm2
    /* up: row i-1 */
    movq    %rcx, %rax
    decq    %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rsi
    movsd   (%rsi,%r11,8), %xmm3
    /* down: row i+1 */
    movq    %rcx, %rax
    incq    %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rsi
    movsd   (%rsi,%r11,8), %xmm4

    /* Add all */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    /* Store to B */
    movsd   %xmm0, (%r10,%r11,8)

    incq    %r11
    jmp     .Lj_loop_AB

.Lnext_row_AB:
    incq    %rcx
    jmp     .Li_loop_AB

.Lfrom_done:

    /* From B -> A */
    movq    $1, %rcx
.Li_loop_BA:
    movq    %r13, %rax
    subq    $1, %rax
    cmpq    %rax, %rcx
    jge     .Lto_done

    /* Base pointers */
    movq    %rcx, %r8
    imulq   %r13, %r8
    leaq    (%r14,%r8,8), %r9   /* &A[i][0] */
    leaq    (%r15,%r8,8), %r10  /* &B[i][0] */

    movq    $1, %r11

.Lj_loop_BA:
    movq    %r13, %rsi
    subq    $1, %rsi
    cmpq    %rsi, %r11
    jge     .Lnext_row_BA

    /* Load center from B */
    movsd   (%r10,%r11,8), %xmm0
    /* left */
    movsd   -8(%r10,%r11,8), %xmm1
    /* right */
    movsd   8(%r10,%r11,8), %xmm2
    /* up */
    movq    %rcx, %rax
    decq    %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rsi
    movsd   (%rsi,%r11,8), %xmm3
    /* down */
    movq    %rcx, %rax
    incq    %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rsi
    movsd   (%rsi,%r11,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%r9,%r11,8)

    incq    %r11
    jmp     .Lj_loop_BA

.Lnext_row_BA:
    incq    %rcx
    jmp     .Li_loop_BA

.Lto_done:
    incq    %rbx
    jmp     .Ltstep_loop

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
