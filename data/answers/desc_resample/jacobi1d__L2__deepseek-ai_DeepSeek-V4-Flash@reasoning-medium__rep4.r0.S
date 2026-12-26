/* jacobi1d.s - x86-64 AVX implementation of 3-point Jacobi stencil */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* Constants */
        .section .rodata
        .align 32
.LC1_quad:
        .double 0.33333333333333333333, 0.33333333333333333333
        .double 0.33333333333333333333, 0.33333333333333333333

/* void jacobi1d(long tsteps, long n, double *A, double *B) */
jacobi1d:
        /* Save callee-saved registers */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Move arguments to callee-saved registers */
        movq    %rdi, %r15          /* tsteps */
        movq    %rsi, %r14          /* n */
        movq    %rdx, %r13          /* A */
        movq    %rcx, %r12          /* B */

        /* rbx = interior count = n - 2 */
        movq    %r14, %rbx
        subq    $2, %rbx

        /* Load constant 1/3 into ymm0 (4 copies) */
        vmovupd .LC1_quad(%rip), %ymm0

        /* If tsteps <= 0, return */
        testq   %r15, %r15
        jle     .Lend

.Louter:
        /* ===== Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ===== */
        cmpq    $4, %rbx
        jl      .Lphase1_scalar

        /* Vector loop: i = 1, 5, 9, ... while i <= n-5 */
        movl    $1, %r8d             /* i = 1 */
        movq    %r14, %r9
        subq    $5, %r9              /* r9 = n - 5 */
.Lphase1_vec_loop:
        /* Load A[i-1], A[i], A[i+1] (each 4 doubles) */
        leaq    -8(%r13,%r8,8), %rax
        vmovupd (%rax), %ymm1        /* left = A[i-1..i+2] */
        leaq    (%r13,%r8,8), %rax
        vmovupd (%rax), %ymm2        /* center = A[i..i+3] */
        leaq    8(%r13,%r8,8), %rax
        vmovupd (%rax), %ymm3        /* right = A[i+1..i+4] */

        vaddpd  %ymm1, %ymm2, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4

        /* Store to B[i..i+3] */
        leaq    (%r12,%r8,8), %rax
        vmovupd %ymm4, (%rax)

        addq    $4, %r8
        cmpq    %r9, %r8
        jle     .Lphase1_vec_loop

.Lphase1_tail:
        /* Scalar tail for remaining interior elements */
        movq    %r14, %rax
        subq    $2, %rax             /* n-2 */
        cmpq    %rax, %r8
        jg      .Lphase1_done
.Lphase1_scalar_loop:
        /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
        leaq    -8(%r13,%r8,8), %rax
        movsd   (%rax), %xmm1
        leaq    (%r13,%r8,8), %rax
        movsd   (%rax), %xmm2
        leaq    8(%r13,%r8,8), %rax
        movsd   (%rax), %xmm3
        addsd   %xmm1, %xmm2
        addsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2         /* xmm0 low double = 1/3 */
        leaq    (%r12,%r8,8), %rax
        movsd   %xmm2, (%rax)

        incq    %r8
        cmpq    %rax, %r8            /* compare with n-2? We already loaded rax */
        movq    %r14, %rax
        subq    $2, %rax
        cmpq    %rax, %r8
        jle     .Lphase1_scalar_loop
.Lphase1_done:

        /* ===== Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ===== */
        cmpq    $4, %rbx
        jl      .Lphase2_scalar

        movl    $1, %r8d
        movq    %r14, %r9
        subq    $5, %r9              /* n-5 */
.Lphase2_vec_loop:
        /* Load B[i-1], B[i], B[i+1] */
        leaq    -8(%r12,%r8,8), %rax
        vmovupd (%rax), %ymm1
        leaq    (%r12,%r8,8), %rax
        vmovupd (%rax), %ymm2
        leaq    8(%r12,%r8,8), %rax
        vmovupd (%rax), %ymm3

        vaddpd  %ymm1, %ymm2, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4

        /* Store to A[i..i+3] */
        leaq    (%r13,%r8,8), %rax
        vmovupd %ymm4, (%rax)

        addq    $4, %r8
        cmpq    %r9, %r8
        jle     .Lphase2_vec_loop

.Lphase2_tail:
        movq    %r14, %rax
        subq    $2, %rax
        cmpq    %rax, %r8
        jg      .Lphase2_done
.Lphase2_scalar_loop:
        /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
        leaq    -8(%r12,%r8,8), %rax
        movsd   (%rax), %xmm1
        leaq    (%r12,%r8,8), %rax
        movsd   (%rax), %xmm2
        leaq    8(%r12,%r8,8), %rax
        movsd   (%rax), %xmm3
        addsd   %xmm1, %xmm2
        addsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        leaq    (%r13,%r8,8), %rax
        movsd   %xmm2, (%rax)

        incq    %r8
        movq    %r14, %rax
        subq    $2, %rax
        cmpq    %rax, %r8
        jle     .Lphase2_scalar_loop
.Lphase2_done:

        /* Decrement tsteps, loop */
        decq    %r15
        jnz     .Louter

.Lend:
        vzeroupper
        /* Restore registers */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
