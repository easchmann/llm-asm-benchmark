/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For each time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0,  i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0,  i = 1 .. n-2
 * Elements 0 and n-1 of both arrays are never written.
 * The two sweeps are independent over i, so both are vectorised
 * (4 doubles per AVX iteration), with a scalar tail for the remainder.
 * No function is called; only AVX/SSE2 arithmetic is used.
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        .cfi_startproc
        endbr64

        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lret
        leaq    -2(%rsi), %rsi          /* rsi = m = n-2 interior elements */
        testq   %rsi, %rsi
        jle     .Lret

        vbroadcastsd .LC0(%rip), %ymm3  /* 3.0 3.0 3.0 3.0 */

/* ---------------- time step loop ---------------- */
.Ltloop:

        /* ---- sweep 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---- */
        leaq    8(%rdx), %rax           /* &A[1]            */
        leaq    8(%rcx), %r8            /* &B[1]            */
        movq    %rsi, %r9
        shrq    $2, %r9                 /* full vector chunks (4 elems) */
        jz      .Lb_scalar_head

.Lb_vec:
        vmovupd -8(%rax), %ymm0         /* A[i-1 .. i+2] */
        vmovupd  0(%rax), %ymm1         /* A[i   .. i+3] */
        vmovupd  8(%rax), %ymm2         /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     .Lb_vec

.Lb_scalar_head:
        movq    %rsi, %r10
        andq    $3, %r10                /* tail = m % 4 */
        jz      .La_head

.Lb_scalar:
        vmovsd  -8(%rax), %xmm0
        vaddsd   0(%rax), %xmm0, %xmm0
        vaddsd   8(%rax), %xmm0, %xmm0
        vdivsd   %xmm3, %xmm0, %xmm0
        vmovsd   %xmm0, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r10
        jnz     .Lb_scalar

.La_head:
        /* ---- sweep 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---- */
        leaq    8(%rdx), %rax           /* &A[1] */
        leaq    8(%rcx), %r8            /* &B[1] */
        movq    %rsi, %r9
        shrq    $2, %r9
        jz      .La_scalar_head

.La_vec:
        vmovupd -8(%r8), %ymm0          /* B[i-1 .. i+2] */
        vmovupd  0(%r8), %ymm1          /* B[i   .. i+3] */
        vmovupd  8(%r8), %ymm2          /* B[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     .La_vec

.La_scalar_head:
        movq    %rsi, %r10
        andq    $3, %r10
        jz      .Lnext

.La_scalar:
        vmovsd  -8(%r8), %xmm0
        vaddsd   0(%r8), %xmm0, %xmm0
        vaddsd   8(%r8), %xmm0, %xmm0
        vdivsd   %xmm3, %xmm0, %xmm0
        vmovsd   %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r10
        jnz     .La_scalar

.Lnext:
        decq    %rdi
        jnz     .Ltloop

.Lret:
        vzeroupper
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
