/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (long t = 0; t < tsteps; t++) {
 *       for (long i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (long i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * The two sweeps of one time step are executed as a single sweep body that runs
 * 2*tsteps times, alternating the roles of source and destination array.
 *
 * One sweep, for the interior indices i = 1 .. n-2, computes
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * in exactly the C operation order (two additions left-to-right, then a real
 * division -- no FMA, no reciprocal multiplication), so the result is bit
 * identical to a non-fast-math C build.
 *
 * Sweep body:
 *   - main loop: 4 doubles per iteration with packed AVX (256-bit) doubles,
 *   - tail: 2 doubles with 128-bit (SSE2 instruction set, VEX encoded) ops,
 *   - tail: 1 double with scalar SSE2 ops,
 * and those write exactly the elements 1..n-2 of dst and read only inside
 * src[0 .. n-1].
 *
 * Register use (System V AMD64, leaf function, no calls, no stack arguments):
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (arguments, scratch afterwards)
 *   rbx  = remaining sweeps = 2*tsteps          (callee saved)
 *   r12  = m = n-2, number of interior points   (callee saved)
 *   r13  = src, array read by the current sweep (callee saved)
 *   r14  = dst, array written by the current sweep (callee saved)
 *   r15  = o = dst - src, signed byte offset to the store address (callee saved)
 *   r8   = p, running pointer, p == &src[i-1]
 *   rcx  = vector iteration counter
 *   ymm15 = 3.0 in all lanes (never a destination --> its lanes stay valid)
 *   ymm0..3 = loaded vectors and accumulator
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* guards: tsteps <= 0 or n < 3 => nothing to do */
        testq   %rdi, %rdi
        jle     .Lempty
        cmpq    $3, %rsi
        jl      .Lempty

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (%rdi,%rdi), %rbx           /* sweeps = 2*tsteps            */
        leaq    -2(%rsi), %r12              /* m = n-2 interior points      */
        movq    %rdx, %r13                  /* src = A (first sweep reads A)*/
        movq    %rcx, %r14                  /* dst = B (first sweep writes B)*/

        vbroadcastsd .LC3(%rip), %ymm15     /* 3.0 in all four lanes        */

        .p2align 4
.Lsweep:
        movq    %r14, %r15
        subq    %r13, %r15                  /* o = dst - src (bytes)        */
        movq    %r13, %r8                   /* p = &src[0]                  */

        movq    %r12, %rcx
        shrq    $2, %rcx                    /* v = m >> 2                   */
        je      .Ltail2                     /* no full vector?              */

        .p2align 4
.Lvloop:
        /* outputs i = 4j+1 .. 4j+4 :
           p = &src[i-1] ; reads [p], [p+8], [p+16] ; store at [p+o+8]      */
        vmovupd (%r8), %ymm0                /* src[i-1 .. i+2]              */
        vmovupd 8(%r8), %ymm1               /* src[i   .. i+3]              */
        vmovupd 16(%r8), %ymm2              /* src[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm3         /* (src[i-1] + src[i])          */
        vaddpd  %ymm2, %ymm3, %ymm3         /* + src[i+1]                   */
        vdivpd  %ymm15, %ymm3, %ymm3        /* / 3.0                        */
        vmovupd %ymm3, 8(%r8,%r15)          /* dst[i .. i+3]                */
        addq    $32, %r8
        decq    %rcx
        jne     .Lvloop

.Ltail2:
        testq   $2, %r12                    /* (m & 2) ? two elements left  */
        je      .Ltail1
        vmovupd (%r8), %xmm0                /* two doubles, 128-bit form    */
        vmovupd 8(%r8), %xmm1
        vmovupd 16(%r8), %xmm2
        vaddpd  %xmm1, %xmm0, %xmm3
        vaddpd  %xmm2, %xmm3, %xmm3
        vdivpd  %xmm15, %xmm3, %xmm3        /* xmm15 lanes 0,1 = 3.0, 3.0   */
        vmovupd %xmm3, 8(%r8,%r15)
        addq    $16, %r8

.Ltail1:
        testq   $1, %r12                    /* (m & 1) ? one element left   */
        je      .Lswap
        vmovsd  (%r8), %xmm0
        vmovsd  8(%r8), %xmm1
        vmovsd  16(%r8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vdivsd  .LC3(%rip), %xmm3, %xmm3    /* scalar division by 3.0       */
        vmovsd  %xmm3, 8(%r8,%r15)

.Lswap:
        movq    %r13, %rax                  /* swap src <-> dst             */
        movq    %r14, %r13
        movq    %rax, %r14
        decq    %rbx
        jne     .Lsweep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.Lempty:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
