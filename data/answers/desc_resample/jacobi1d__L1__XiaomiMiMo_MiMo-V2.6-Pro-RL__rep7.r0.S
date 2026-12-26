/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   repeat tsteps times:
 *      for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *      for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Only interior elements (1 .. n-2) are stored; A[0], A[n-1], B[0], B[n-1]
 * are never written.  A and B are assumed non-overlapping, n >= 3,
 * tsteps >= 1.  The arithmetic uses double precision division by 3.0
 * (exact IEEE semantics), and the sums are added left-to-right exactly
 * as in the C source.
 *
 * The interior loop is vectorised with AVX (256-bit) vectors: 4 outputs
 * per iteration are produced from three shifted loads of the input array.
 * A scalar tail handles the remaining 0..3 elements, and reads stay inside
 * the arrays at all times.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* -------- trivial cases ------------------------------------- */
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lexit
        cmpq    $3, %rsi                /* n < 3      -> no interior     */
        jl      .Lexit

        /* -------- broadcast 3.0 into ymm8 / xmm8 -------------------- */
        movabs  $0x4008000000000000, %rax      /* bits of +3.0 */
        pushq   %rax
        vbroadcastsd (%rsp), %ymm8
        popq    %rax

        /* -------- number of interior elements ----------------------- */
        leaq    -2(%rsi), %r8                   /* r8 = n-2  (>= 1) */

        /* =================== time stepping loop ==================== */
.Lstep:

        /* ---- pass 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
        movq    %rdx, %r10              /* read  cursor = &A[i-1], i = 1 */
        leaq    8(%rcx), %r11           /* write cursor = &B[1]          */
        movq    %r8, %r9
        shrq    $2, %r9                 /* 4 outputs per iteration       */
        jz      .Lb_tail

        .p2align 4
.Lb_vec:
        vmovupd (%r10),   %ymm0         /* A[i-1 .. i+2] */
        vmovupd 8(%r10),  %ymm1         /* A[i   .. i+3] */
        vmovupd 16(%r10), %ymm2         /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1]+A[i]) .. */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + A[i+1]          */
        vdivpd  %ymm8, %ymm0, %ymm0     /* / 3              */
        vmovupd %ymm0, (%r11)           /* B[i .. i+3]      */
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     .Lb_vec

.Lb_tail:
        movq    %r8, %r9
        andq    $3, %r9                 /* 0..3 outputs left */
        jz      .Lpass2

        .p2align 4
.Lb_scl:
        vmovsd  (%r10),   %xmm0
        vaddsd  8(%r10),  %xmm0, %xmm0
        vaddsd  16(%r10), %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     .Lb_scl

        /* ---- pass 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
.Lpass2:
        movq    %rcx, %r10              /* read  cursor = &B[i-1] */
        leaq    8(%rdx), %r11           /* write cursor = &A[1]   */
        movq    %r8, %r9
        shrq    $2, %r9
        jz      .La_tail

        .p2align 4
.La_vec:
        vmovupd (%r10),   %ymm0
        vmovupd 8(%r10),  %ymm1
        vmovupd 16(%r10), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     .La_vec

.La_tail:
        movq    %r8, %r9
        andq    $3, %r9
        jz      .Lnext

        .p2align 4
.La_scl:
        vmovsd  (%r10),   %xmm0
        vaddsd  8(%r10),  %xmm0, %xmm0
        vaddsd  16(%r10), %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     .La_scl

        /* ---- next time step ---------------------------------------- */
.Lnext:
        decq    %rdi
        jnz     .Lstep

.Lexit:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
