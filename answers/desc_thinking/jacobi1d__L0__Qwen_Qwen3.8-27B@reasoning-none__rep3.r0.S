/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64 calling convention:
 *   %rdi = tsteps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 */

    .text
    .globl jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %rbx

    /* Save arguments */
    movq    %rdi, %r12   /* tsteps */
    movq    %rsi, %r13   /* n */
    movq    %rdx, %r14   /* A */
    movq    %rcx, %r15   /* B */

    /* Preload 1.0/3.0 */
    movsd   Ldiv3(%rip), %xmm0

    /* Outer loop: t = 0; t < tsteps; t++ */
outer_loop:
    /* First inner loop: for i = 1; i < n-1; i++
       B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
       i is implicit via pointers. We'll use rax as i (long).
       A pointer for element i: r14 + i*8
       We need A[i-1], A[i], A[i+1].
       
       Let's use a loop where rax = i, starting at 1.
       End condition: i < n-1, i.e., i < r13 - 1, i.e., i + 1 < r13, i.e., i <= r13 - 2.
    */
    movq    $1, %rax
    movq    %r13, %rbx       /* rbx = n, used for limit */
    leaq    -1(%rbx), %r11   /* r11 = n - 1, loop while rax < r11 */

loop1:
    /* Compute A[i-1] + A[i] + A[i+1] */
    leaq    (%r14,%rax,8), %r10   /* r10 = A + i*8 */
    movsd   -8(%r10), %xmm1       /* xmm1 = A[i-1] */
    movsd   (%r10), %xmm2         /* xmm2 = A[i] */
    movsd   8(%r10), %xmm3        /* xmm3 = A[i+1] */
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2          /* xmm2 = (A[i-1]+A[i]+A[i+1])/3 */
    /* Store to B[i] */
    leaq    (%r15,%rax,8), %r10   /* r10 = B + i*8 */
    movsd   %xmm2, (%r10)

    incq    %rax
    cmpq    %rax, %r11
    jl      loop1

    /* Second inner loop: for i = 1; i < n-1; i++
       A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    */
    movq    $1, %rax
    leaq    -1(%rbx), %r11   /* r11 = n - 1 */

loop2:
    /* Compute B[i-1] + B[i] + B[i+1] */
    leaq    (%r15,%rax,8), %r10   /* r10 = B + i*8 */
    movsd   -8(%r10), %xmm1       /* xmm1 = B[i-1] */
    movsd   (%r10), %xmm2         /* xmm2 = B[i] */
    movsd   8(%r10), %xmm3        /* xmm3 = B[i+1] */
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2          /* xmm2 = (B[i-1]+B[i]+B[i+1])/3 */
    /* Store to A[i] */
    leaq    (%r14,%rax,8), %r10   /* r10 = A + i*8 */
    movsd   %xmm2, (%r10)

    incq    %rax
    cmpq    %rax, %r11
    jl      loop2

    /* End of outer loop body */
    decq    %r12
    jne     outer_loop

    /* Epilogue */
    popq    %rbx
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
Ldiv3:
    .double 0.33333333333333331482961625624739099293947219848633
    .size   Ldiv3, 8

    .section .note.GNU-stack,"",@progbits
