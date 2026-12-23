/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * repeat tsteps times:
 *     B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
 *     A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * System V AMD64:  rdi=tsteps, rsi=n, rdx=A, rcx=B
 * The two sweeps are identical, so the body is written once and
 * executed twice per time step with the source/destination pointers
 * swapped after each sweep.
 *
 * Vectorized with AVX2 (4 doubles per iteration); the vector loop
 * touches only indices 0..n-1 of the source array and writes only
 * indices 1..n-2 of the destination array, so it is fully in bounds.
 * A scalar tail handles the remaining (n-2) mod 4 elements.
 */

        .file   "jacobi1d.S"

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0                     /* exact divisor, matches C "/ 3" */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone
        cmpq    $3, %rsi                /* n < 3    -> nothing to do */
        jl      .Ldone

        leaq    -2(%rsi), %r10          /* r10 = n-2 = #elements updated  */
        vbroadcastsd .LC0(%rip), %ymm3  /* ymm3 = 3.0 in all 4 lanes      */
        movq    %rdx, %r8               /* r8 = source array (read)       */
        movq    %rcx, %r9               /* r9 = destination array (write) */

        .p2align 4
.Ltloop:                                /* --- one time step --- */
        movl    $2, %r11d               /* two sweeps per time step */

        .p2align 4
.Lphase:                                /* --- one sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 --- */
        movq    %r10, %rax
        shrq    $2, %rax                /* rax = (n-2)/4 full 4-wide chunks */
        leaq    8(%r8), %rcx            /* rcx = &src[1] */
        leaq    8(%r9), %rdx            /* rdx = &dst[1] */
        testq   %rax, %rax
        jz      .Ltail

        .p2align 4
.Lvloop:
        vmovupd -8(%rcx), %ymm0         /* src[i-1 .. i+2] */
        vmovupd  0(%rcx), %ymm1         /* src[i   .. i+3] */
        vmovupd  8(%rcx), %ymm2         /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm4     /* (a+b)           */
        vaddpd  %ymm2, %ymm4, %ymm4     /* ((a+b)+c)       */
        vdivpd  %ymm3, %ymm4, %ymm4     /* / 3.0           */
        vmovupd %ymm4, 0(%rdx)          /* dst[i .. i+3]   */
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jnz     .Lvloop

.Ltail:                                 /* scalar remainder: (n-2) mod 4 elements */
        movq    %r10, %rax
        andq    $3, %rax
        jz      .Lswap

        .p2align 4
.Lsloop:
        vmovsd  -8(%rcx), %xmm0         /* A[i-1] */
        vaddsd   0(%rcx), %xmm0, %xmm0  /* + A[i] */
        vaddsd   8(%rcx), %xmm0, %xmm0  /* + A[i+1] */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0  (xmm3 lane0 = 3.0) */
        vmovsd  %xmm0, 0(%rdx)
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rax
        jnz     .Lsloop

.Lswap:                                 /* swap source and destination arrays */
        movq    %r8, %rax
        movq    %r9, %r8
        movq    %rax, %r9
        decq    %r11
        jnz     .Lphase                 /* second sweep */
        decq    %rdi
        jnz     .Ltloop                 /* next time step */

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
