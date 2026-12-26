/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each full iteration of the reference loop does two "half-steps" over the
 * interior [1, n-2] with the roles of A and B swapped between them, so we
 * simply run 2*tsteps identical half-steps, swapping the two pointers after
 * every one of them.  After an even number of swaps the pointers are back
 * where they started.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    leaq    (%rdi,%rdi), %rdi          /* rdi = 2 * tsteps  (half-steps)   */

    movq    %rsi, %r9
    decq    %r9                        /* r9 = n - 1                       */

    movq    %rsi, %r8
    subq    $2, %r8                    /* r8 = n - 2                       */
    andq    $-4, %r8                   /* multiple of 4 interior elements  */
    incq    %r8                        /* r8 = 1 + ((n-2) & -4)            */
                                       /* vector end (exclusive)           */

    vbroadcastsd .Lthree(%rip), %ymm2  /* 3.0 in all four lanes            */

    .p2align 4
.Lhalf:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---- vector part: i = 1, 5, 9, ... while i < r8 ------------------- */
    movq    $1, %rax
    cmpq    %r8, %rax
    jge     .Lscalar

    .p2align 4
.Lvector:
    vmovupd -8(%rdx,%rax,8), %ymm0     /* src[i-1 .. i+2]                  */
    vaddpd   (%rdx,%rax,8), %ymm0, %ymm0   /* + src[i   .. i+3]            */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   /* + src[i+1 .. i+4]            */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)       /* dst[i .. i+3]                    */
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector

    /* ---- scalar tail: i = r8 .. n-2 ----------------------------------- */
.Lscalar:
    movq    %r8, %rax
    cmpq    %r9, %rax
    jge     .Lswap

    .p2align 4
.Lscal:
    vmovsd  -8(%rdx,%rax,8), %xmm0     /* src[i-1]                         */
    vaddsd   (%rdx,%rax,8), %xmm0, %xmm0   /* + src[i]                     */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0   /* + src[i+1]                   */
    vdivsd  %xmm2, %xmm0, %xmm0        /* xmm2 lane 0 holds 3.0           */
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscal

    /* ---- swap source/destination and iterate -------------------------- */
.Lswap:
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalf

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0

    .section .note.GNU-stack,"",@progbits
