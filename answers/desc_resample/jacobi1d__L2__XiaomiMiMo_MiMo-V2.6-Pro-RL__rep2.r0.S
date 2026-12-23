/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * SysV ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep performs two 3-point Jacobi sweeps:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 * Elements 0 and n-1 (boundaries) are never written.
 *
 * The two sweeps of a timestep are the same computation with the roles of
 * A and B exchanged, so we simply run 2*tsteps sweeps and swap the source
 * and destination pointers after each one.
 *
 * Each sweep processes the interior in 4-element vector chunks (AVX, 256-bit
 * packed doubles) and finishes with at most 3 scalar iterations.
 *
 * Summation order per element is (x[i-1] + x[i]) + x[i+1] and the division
 * is a true IEEE division by 3.0, matching the C expression exactly.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* nothing to do if tsteps < 1 or n < 3 */
        testq   %rdi, %rdi
        jle     .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        /* ymm15 = [3.0  3.0  3.0  3.0]  (xmm15 low double = 3.0 as well) */
        vbroadcastsd  .LC0(%rip), %ymm15

        movq    %rdx, %r8               /* src = A for the first sweep  */
        movq    %rcx, %r9               /* dst = B for the first sweep  */
        leaq    -2(%rsi), %r11          /* m = n-2 interior elements    */
        leaq    (%rdi,%rdi), %rdi       /* total sweeps = 2 * tsteps    */

.Lsweep:
        /* ---------------- vector part: chunks of 4 ---------------- */
        movq    %r11, %rax
        shrq    $2, %rax                /* chunks = m / 4               */
        jz      .Ltail_setup
        movq    %r8, %rdx               /* p_src = &src[0]              */
        leaq    8(%r9), %r10            /* p_dst = &dst[1]              */
        .p2align 4
.Lvec:
        vmovupd      (%rdx), %ymm0      /* src[i-1 .. i+2]              */
        vmovupd    8(%rdx), %ymm1      /* src[i   .. i+3]              */
        vmovupd   16(%rdx), %ymm2      /* src[i+1 .. i+4]              */
        vaddpd   %ymm1, %ymm0, %ymm0   /* (src[i-1] + src[i])          */
        vaddpd   %ymm2, %ymm0, %ymm0   /*      + src[i+1]              */
        vdivpd   %ymm15, %ymm0, %ymm0  /* / 3                          */
        vmovupd  %ymm0, (%r10)         /* dst[i .. i+3]                */
        addq     $32, %rdx
        addq     $32, %r10
        decq     %rax
        jnz      .Lvec

.Ltail_setup:
        /* ------------- scalar tail: at most 3 elements ------------- */
        movq    %r11, %rcx
        andq    $3, %rcx                /* remaining = m % 4            */
        jz      .Lnext
        movq    %r11, %rax
        andq    $-4, %rax               /* done = m & ~3                */
        leaq    (%r8,%rax,8), %rdx      /* &src[done]    (= src[i-1])   */
        incq    %rax
        leaq    (%r9,%rax,8), %r10      /* &dst[done+1]  (= dst[i])     */
        .p2align 4
.Ltail:
        movsd      (%rdx), %xmm0        /* src[i-1]                     */
        addsd    8(%rdx), %xmm0         /* + src[i]                     */
        addsd   16(%rdx), %xmm0         /* + src[i+1]                   */
        divsd   %xmm15, %xmm0           /* / 3                          */
        movsd   %xmm0, (%r10)
        addq     $8, %rdx
        addq     $8, %r10
        decq     %rcx
        jnz      .Ltail

.Lnext:
        xchgq   %r8, %r9                /* next sweep swaps src and dst */
        decq    %rdi
        jnz     .Lsweep

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC0:
        .double 3.0
