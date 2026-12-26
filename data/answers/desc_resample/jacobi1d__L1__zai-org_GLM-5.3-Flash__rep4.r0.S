/*
 * jacobi1d - 1-D Jacobi stencil over two arrays.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Repeats tsteps times:
 *     for i = 1 .. n-2:  B[i] <- (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2:  A[i] <- (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays are read-only boundary values.
 * A and B do not overlap; n >= 3 and tsteps >= 1.
 *
 * GNU assembler, AT&T syntax, x86-64 System V, uses AVX2 (no AVX-512).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do     */
        jle     .Ldone
        cmpq    $3, %rsi                /* n < 3 -> no interior points      */
        jl      .Ldone

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              /* rbx = remaining tsteps           */
        movq    %rsi, %r12              /* r12 = n                          */
        movq    %rdx, %r13              /* r13 = A                          */
        movq    %rcx, %r14              /* r14 = B                          */

        /* 3.0 broadcast into ymm4 (low xmm4 used by scalar tails) */
        vbroadcastsd .LCthree(%rip), %ymm4

.Ltstep:
        /* ---------- pass 1: B[i] <- (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
        movq    %r13, %r10              /* r10 = read pointer  (A)          */
        movq    %r14, %r11              /* r11 = write pointer (B)          */
        leaq    -2(%r12), %rax          /* rax = number of interior points  */
        movq    %rax, %rcx
        andq    $3, %rcx                /* rcx = scalar remainder           */
        shrq    $2, %rax                /* rax = full 4-wide vectors        */
        testq   %rax, %rax
        je      .LscalB

.LvecB:
        /* vectors: i = start .. start+3, reads A[(i-1) .. (i+4)] */
        vmovupd (%r10), %ymm0           /* A[i-1 .. i+2]                    */
        vmovupd 8(%r10), %ymm1          /* A[i   .. i+3]                    */
        vmovupd 16(%r10), %ymm2         /* A[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)           /* B[i .. i+3]                      */
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jne     .LvecB

.LscalB:
        /* scalar remainder: up to 3 interior points */
        testq   %rcx, %rcx
        je      .LpassB
.LscalBloop:
        vmovsd  (%r10), %xmm0           /* A[i-1]                           */
        vaddsd  8(%r10), %xmm0, %xmm0   /* + A[i]                           */
        vaddsd  16(%r10), %xmm0, %xmm0  /* + A[i+1]                         */
        vdivsd  %xmm4, %xmm0, %xmm0     /* / 3.0                            */
        vmovsd  %xmm0, (%r11)           /* B[i]                             */
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jne     .LscalBloop

.LpassB:
        /* ---------- pass 2: A[i] <- (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
        movq    %r14, %r10              /* r10 = read pointer  (B)          */
        movq    %r13, %r11              /* r11 = write pointer (A)          */
        leaq    -2(%r12), %rax          /* rax = number of interior points  */
        movq    %rax, %rcx
        andq    $3, %rcx                /* rcx = scalar remainder           */
        shrq    $2, %rax                /* rax = full 4-wide vectors        */
        testq   %rax, %rax
        je      .LscalA

.LvecA:
        vmovupd (%r10), %ymm0           /* B[i-1 .. i+2]                    */
        vmovupd 8(%r10), %ymm1          /* B[i   .. i+3]                    */
        vmovupd 16(%r10), %ymm2         /* B[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)           /* A[i .. i+3]                      */
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jne     .LvecA

.LscalA:
        /* scalar remainder: up to 3 interior points */
        testq   %rcx, %rcx
        je      .Lnext
.LscalAloop:
        vmovsd  (%r10), %xmm0           /* B[i-1]                           */
        vaddsd  8(%r10), %xmm0, %xmm0   /* + B[i]                           */
        vaddsd  16(%r10), %xmm0, %xmm0  /* + B[i+1]                         */
        vdivsd  %xmm4, %xmm0, %xmm0     /* / 3.0                            */
        vmovsd  %xmm0, (%r11)           /* A[i]                             */
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jne     .LscalAloop

.Lnext:
        decq    %rbx
        jne     .Ltstep

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Ldone:
        ret
        .size   jacobi1d, . - jacobi1d

/*
 * IEEE-754 double 3.0 = 0x4008000000000000 (little-endian: low word first)
 */
        .section .rodata
        .align  8
.LCthree:
        .long   0x00000000
        .long   0x40080000
