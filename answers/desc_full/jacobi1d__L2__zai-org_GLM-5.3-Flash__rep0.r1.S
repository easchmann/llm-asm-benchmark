/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * tsteps steps of a 3-point Jacobi stencil over interior points
 * 1 <= i <= n-2.  Each timestep:
 *   1) B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   2) A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 * Elements 0 and n-1 of both A and B are never written.
 *
 * GNU assembler (AT&T syntax), System V AMD64 ABI, Linux.
 * AVX (256-bit) for the bulk, scalar AVX for the tail remainder.
 */
        .text
        .globl  jacobi1d
        .p2align 4
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx          /* rbx = tsteps counter                */
        movq    %rdx, %r12          /* r12 = A                             */
        movq    %rcx, %r13          /* r13 = B                             */

        /* Interior point count: M = n - 2 (points i = 1 .. M)            */
        leaq    -2(%rsi), %r10      /* r10 = M                             */
        movq    %r10, %r8
        shrq    $2, %r8             /* r8  = q = M / 4  vector iterations  */
        movq    %r8, %r11
        shlq    $5, %r11            /* r11 = q * 32 bytes of vector stride */
        andl    $3, %r10d           /* r10 = M % 4      scalar tail count  */

        /* ymm15 = { 3.0, 3.0, 3.0, 3.0 } */
        vmovddup .LC0(%rip), %ymm15

.Lstep:
        /* ---------------------------------------------------------------
         * Half 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 4k+1 .. 4k+4
         * Load A[4k .. 4k+3], A[4k+1 .. 4k+4], A[4k+2 .. 4k+5];
         * every lane j then holds A[4k+j] + A[4k+j+1] + A[4k+j+2],
         * which is exactly (A[i-1] + A[i] + A[i+1]) for i = 4k+j+1.
         * Store to B[4k+1 .. 4k+4].
         * --------------------------------------------------------------- */
        xorl    %eax, %eax
.Lvec1:
        vmovupd (%r12,%rax), %ymm0      /* A[i-1 .. i+2] */
        vaddpd  8(%r12,%rax), %ymm0, %ymm0   /* + A[i .. i+3] */
        vaddpd  16(%r12,%rax), %ymm0, %ymm0  /* + A[i+1 .. i+4] */
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%r13,%rax)     /* B[i .. i+3]   */
        addq    $32, %rax
        cmpq    %r11, %rax
        jb      .Lvec1

        /* Scalar tail: i = 4q+1 .. M (i.e. up to n-2) */
        testq   %r10, %r10
        jz      .LnoTail1
        leaq    (%r12,%r11), %r8        /* &A[4q]   (i-1) */
        leaq    8(%r13,%r11), %r9       /* &B[4q+1] (i)   */
        movq    %r10, %rsi
.Ltail1:
        vmovsd  (%r8), %xmm0            /* A[i-1] */
        vaddsd  8(%r8), %xmm0, %xmm0    /* + A[i] */
        vaddsd  16(%r8), %xmm0, %xmm0   /* + A[i+1] */
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)            /* B[i] */
        addq    $8, %r8
        addq    $9, %r9
        subq    $1, %rsi
        jnz     .Ltail1
.LnoTail1:

        /* ---------------------------------------------------------------
         * Half 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3   (roles swapped)
         * --------------------------------------------------------------- */
        xorl    %eax, %eax
.Lvec2:
        vmovupd (%r13,%rax), %ymm0      /* B[i-1 .. i+2] */
        vaddpd  8(%r13,%rax), %ymm0, %ymm0
        vaddpd  16(%r13,%rax), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%r12,%rax)     /* A[i .. i+3] */
        addq    $32, %rax
        cmpq    %r11, %rax
        jb      .Lvec2

        /* Scalar tail */
        testq   %r10, %r10
        jz      .LnoTail2
        leaq    (%r13,%r11), %r8        /* &B[4q]   (i-1) */
        leaq    8(%r12,%r11), %r9       /* &A[4q+1] (i)   */
        movq    %r10, %rsi
.Ltail2:
        vmovsd  (%r8), %xmm0            /* B[i-1] */
        vaddsd  8(%r8), %xmm0, %xmm0    /* + B[i] */
        vaddsd  16(%r8), %xmm0, %xmm0   /* + B[i+1] */
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)            /* A[i] */
        addq    $8, %r8
        addq    $8, %r9
        subq    $1, %rsi
        jnz     .Ltail2
.LnoTail2:

        decq    %rbx
        jnz     .Lstep

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0
