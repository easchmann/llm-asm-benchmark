/* jacobi1d: perform tsteps of 1D Jacobi iteration on arrays A and B.
   void jacobi1d(long tsteps, long n, double *A, double *B)
   n >= 3, tsteps >= 1. Boundary elements (index 0 and n-1) are fixed.
   Each iteration: B[i] = (A[i-1] + A[i] + A[i+1])/3 for interior i,
                    then A[i] = (B[i-1] + B[i] + B[i+1])/3.
   Uses AVX2 for vectorized updates, scalar tail handling. */
        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        pushq   %r12                // callee-saved, used for tsteps
        pushq   %r13                // callee-saved, used for len = n-2

        // len = n - 2
        leaq    -2(%rsi), %r13      // r13 = n - 2
        testq   %r13, %r13
        jle     .Lend               // safety, though n >= 3 => len >= 1

        // load constant 1/3 into ymm15
        vbroadcastsd one_third(%rip), %ymm15

        // r14 = number of full 4-element blocks (len / 4)
        movq    %r13, %r14
        shrq    $2, %r14

        // r12 = tsteps
        movq    %rdi, %r12

.Ltstep_loop:
        // ---- first update: B[i] = (A[i-1] + A[i] + A[i+1])/3 ----
        movq    $1, %r8             // current interior index j
        movq    %r14, %r9           // vector iteration count
        testq   %r9, %r9
        je      .Lb_scalar

.Lb_vector_loop:
        // load A[j-1..j+2] into ymm0
        leaq    -1(%r8), %r10
        vmovupd (%rdx,%r10,8), %ymm0

        // load A[j..j+3] into ymm1
        vmovupd (%rdx,%r8,8), %ymm1

        // load A[j+1..j+4] into ymm2
        leaq    1(%r8), %r10
        vmovupd (%rdx,%r10,8), %ymm2

        // sum and scale
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0

        // store B[j..j+3]
        vmovupd %ymm0, (%rcx,%r8,8)

        addq    $4, %r8
        decq    %r9
        jnz     .Lb_vector_loop

.Lb_scalar:
        // handle remaining elements (if any)
        cmpq    %r13, %r8
        jg      .Lb_done
.Lb_scalar_loop:
        movq    %r8, %r11
        leaq    -1(%r11), %r10
        movsd   (%rdx,%r10,8), %xmm0
        movsd   (%rdx,%r11,8), %xmm1
        leaq    1(%r11), %r10
        movsd   (%rdx,%r10,8), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        mulsd   one_third(%rip), %xmm0
        movsd   %xmm0, (%rcx,%r11,8)
        incq    %r8
        cmpq    %r13, %r8
        jle     .Lb_scalar_loop
.Lb_done:

        // ---- second update: A[i] = (B[i-1] + B[i] + B[i+1])/3 ----
        movq    $1, %r8
        movq    %r14, %r9
        testq   %r9, %r9
        je      .La_scalar

.La_vector_loop:
        // load B[j-1..j+2]
        leaq    -1(%r8), %r10
        vmovupd (%rcx,%r10,8), %ymm0
        // load B[j..j+3]
        vmovupd (%rcx,%r8,8), %ymm1
        // load B[j+1..j+4]
        leaq    1(%r8), %r10
        vmovupd (%rcx,%r10,8), %ymm2

        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0

        // store A[j..j+3]
        vmovupd %ymm0, (%rdx,%r8,8)

        addq    $4, %r8
        decq    %r9
        jnz     .La_vector_loop

.La_scalar:
        cmpq    %r13, %r8
        jg      .La_done
.La_scalar_loop:
        movq    %r8, %r11
        leaq    -1(%r11), %r10
        movsd   (%rcx,%r10,8), %xmm0
        movsd   (%rcx,%r11,8), %xmm1
        leaq    1(%r11), %r10
        movsd   (%rcx,%r10,8), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        mulsd   one_third(%rip), %xmm0
        movsd   %xmm0, (%rdx,%r11,8)
        incq    %r8
        cmpq    %r13, %r8
        jle     .La_scalar_loop
.La_done:

        // repeat tsteps times
        decq    %r12
        jnz     .Ltstep_loop

.Lend:
        vzeroupper                  // clear upper 128 bits of ymm regs
        popq    %r13
        popq    %r12
        ret

        .section .rodata
        .align 8
one_third:
        .double 0.3333333333333333

        .size   jacobi1d, .-jacobi1d
