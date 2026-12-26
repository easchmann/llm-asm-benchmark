/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, System V ABI, GNU assembler, AT&T syntax.
 *
 * Each full Jacobi step is realized as two "half-steps":
 *     half-step 1 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  1 <= i <= n-2
 *     half-step 2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  1 <= i <= n-2
 * Each half-step reads from one array and writes to the other, after which
 * the source/destination pointers are exchanged, so 2*tsteps half-steps bring
 * both pointers back to their original arrays.
 *
 * The interior 1 .. n-2 is processed with a 4-wide AVX tail and a scalar
 * remainder; elements 0 and n-1 of both arrays are never written.
 */

        .section .rodata
        .align 8
.LC0:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* rdi = number of half steps = 2 * tsteps                 */
        leaq    (%rdi,%rdi), %rdi

        /* r9 = end of interior (exclusive) = n - 1                */
        leaq    -1(%rsi), %r9

        /* r8 = end of the vector part = 1 + ((n - 2) & -4)        */
        leaq    -2(%rsi), %r8
        andq    $-4, %r8
        incq    %r8

        /* ymm2 = 3.0 broadcast to all four lanes                  */
        vbroadcastsd .LC0(%rip), %ymm2

        .p2align 4
.Lhalf:
        testq   %rdi, %rdi              /* any half-step left?      */
        jz      .Ldone

        movq    $1, %rax                /* i = 1                    */

        .p2align 4
.Lvec:
        cmpq    %r8, %rax               /* i < r8 ?                 */
        jge     .Lscalar

        /* dst[i..i+3] = (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]) / 3.0 */
        vmovupd -8(%rdx,%rax,8), %ymm0          /* src[i-1 .. i+2]  */
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     /* + src[i .. i+3]  */
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    /* + src[i+1 .. i+4]*/
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)

        addq    $4, %rax
        jmp     .Lvec

        .p2align 4
.Lscalar:
        cmpq    %r9, %rax               /* i <= n - 2 ? (i < n - 1) */
        jge     .Lswap

        /* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0            */
        vmovsd  -8(%rdx,%rax,8), %xmm0          /* src[i-1]         */
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     /* + src[i]         */
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    /* + src[i+1]       */
        vdivsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)

        incq    %rax
        jmp     .Lscalar

.Lswap:
        xchg    %rdx, %rcx              /* swap source / destination */
        decq    %rdi                    /* one half-step consumed     */
        jmp     .Lhalf

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d
