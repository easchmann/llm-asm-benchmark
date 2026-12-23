/*
 * jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeat tsteps times:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 * Elements 0 and n-1 of both arrays are never written.
 *
 * AVX (256-bit) is used for the bulk of the work, plain scalar (VEX SSE)
 * for the at most 3 remaining elements of each sweep.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 5
jacobi1d:
        testq   %rdi, %rdi              /* tsteps >= 1, but be safe */
        jle     .Lexit

        vbroadcastsd .LC0(%rip), %ymm5  /* ymm5 = [3.0, 3.0, 3.0, 3.0] */

.Ltstep:
        /* ---------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------------- */
        movl    $1, %eax                /* i = 1 */
        leaq    -2(%rsi), %r8           /* remaining = n-2 interior elems */

.LBvec:
        cmpq    $4, %r8
        jb      .LBsca
        vmovupd -8(%rdx,%rax,8), %ymm0  /* A[i-1 .. i+2] */
        vmovupd  0(%rdx,%rax,8), %ymm1  /* A[i   .. i+3] */
        vmovupd  8(%rdx,%rax,8), %ymm2  /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1] + A[i]) element-wise */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ... + A[i+1]                 */
        vdivpd  %ymm5, %ymm0, %ymm3     /* / 3.0                        */
        vmovupd %ymm3, (%rcx,%rax,8)    /* B[i .. i+3] */
        addq    $4, %rax
        subq    $4, %r8
        jmp     .LBvec

.LBsca:
        testq   %r8, %r8
        jz      .LBdone
.LBscal:
        vmovsd  -8(%rdx,%rax,8), %xmm0  /* A[i-1] */
        vaddsd   0(%rdx,%rax,8), %xmm0, %xmm0   /* A[i-1] + A[i] */
        vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0   /* ... + A[i+1]  */
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)    /* B[i] */
        addq    $1, %rax
        subq    $1, %r8
        jnz     .LBscal
.LBdone:

        /* ---------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------------- */
        movl    $1, %eax
        leaq    -2(%rsi), %r8

.LAvec:
        cmpq    $4, %r8
        jb      .LAsca
        vmovupd -8(%rcx,%rax,8), %ymm0  /* B[i-1 .. i+2] */
        vmovupd  0(%rcx,%rax,8), %ymm1  /* B[i   .. i+3] */
        vmovupd  8(%rcx,%rax,8), %ymm2  /* B[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm5, %ymm0, %ymm3     /* / 3.0 */
        vmovupd %ymm3, (%rdx,%rax,8)    /* A[i .. i+3] */
        addq    $4, %rax
        subq    $4, %r8
        jmp     .LAvec

.LAsca:
        testq   %r8, %r8
        jz      .LAdone
.LAscal:
        vmovsd  -8(%rcx,%rax,8), %xmm0  /* B[i-1] */
        vaddsd   0(%rcx,%rax,8), %xmm0, %xmm0
        vaddsd   8(%rcx,%rax,8), %xmm0, %xmm0
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)    /* A[i] */
        addq    $1, %rax
        subq    $1, %r8
        jnz     .LAscal
.LAdone:

        subq    $1, %rdi                /* next time step */
        jnz     .Ltstep

.Lexit:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.LC0:
        .double 3.0
