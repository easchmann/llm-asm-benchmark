/*
 * jacobi1d.S - 3-point Jacobi stencil kernel (x86-64, GNU as, AT&T syntax)
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * System V AMD64:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * for t = 0 .. tsteps-1:
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * A[0], A[n-1], B[0] and B[n-1] are fixed boundary values and are never
 * written.  Real double division (vdivpd / vdivsd) together with the
 * left-to-right addition order keeps every element bit-identical to the
 * plain scalar C loop.  The interior sweep is vectorized with AVX
 * (4 doubles per iteration) with a scalar cleanup for the leftovers.
 * Only AVX (VEX-encoded SSEmantik) instructions are used, no AVX-512,
 * and the routine is a leaf (no calls, no callee-saved registers used).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* r9 = 8 * (n - 2) = number of bytes in the interior region */
        lea     -2(%rsi), %r9
        shl     $3, %r9

        test    %rdi, %rdi              /* tsteps == 0: nothing to do   */
        je      .Ldone
        mov     %rdi, %r8               /* timestep countdown           */

        vmovupd .Lc3(%rip), %ymm15      /* ymm15 = 3.0 broadcast        */

.Ltimestep:
        /* ---------- phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
        /* src = %rdx (A), dst = %rcx (B); offset %r10 = 8*j, i.e. i = j+1 */
        xor     %r10d, %r10d
.Lp1_vec:
        lea     32(%r10), %rax
        cmp     %r9, %rax
        jg      .Lp1_tail               /* fewer than 4 interior points left */
        vmovupd (%rdx,%r10), %ymm0      /* A[j .. j+3]                   */
        vmovupd 8(%rdx,%r10), %ymm1     /* A[j+1 .. j+4]                 */
        vmovupd 16(%rdx,%r10), %ymm2    /* A[j+2 .. j+5]                 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0    /* (A[i-1]+A[i]+A[i+1]) / 3.0    */
        vmovupd %ymm0, 8(%rcx,%r10)     /* B[i] .. B[i+3]                */
        add     $32, %r10
        jmp     .Lp1_vec
.Lp1_tail:
        cmp     %r9, %r10
        jge     .Lp1_end
        vmovsd  (%rdx,%r10), %xmm0      /* A[i-1]                        */
        vaddsd  8(%rdx,%r10), %xmm0, %xmm0   /* + A[i]                   */
        vaddsd  16(%rdx,%r10), %xmm0, %xmm0  /* + A[i+1]                 */
        vdivsd  %xmm15, %xmm0, %xmm0    /* / 3.0                         */
        vmovsd  %xmm0, 8(%rcx,%r10)     /* B[i]                          */
        add     $8, %r10
        jmp     .Lp1_tail
.Lp1_end:
        xchg    %rcx, %rdx              /* src becomes B, dst becomes A  */

        /* ---------- phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
        /* identical body: now src = %rdx (B), dst = %rcx (A)               */
        xor     %r10d, %r10d
.Lp2_vec:
        lea     32(%r10), %rax
        cmp     %r9, %rax
        jg      .Lp2_tail
        vmovupd (%rdx,%r10), %ymm0
        vmovupd 8(%rdx,%r10), %ymm1
        vmovupd 16(%rdx,%r10), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%rcx,%r10)
        add     $32, %r10
        jmp     .Lp2_vec
.Lp2_tail:
        cmp     %r9, %r10
        jge     .Lp2_end
        vmovsd  (%rdx,%r10), %xmm0
        vaddsd  8(%rdx,%r10), %xmm0, %xmm0
        vaddsd  16(%rdx,%r10), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rcx,%r10)
        add     $8, %r10
        jmp     .Lp2_tail
.Lp2_end:
        xchg    %rcx, %rdx              /* swap back for next timestep   */
        dec     %r8
        jnz     .Ltimestep

.Ldone:
        vzeroupper
        xor     %eax, %eax
        ret
        .size   jacobi1d, .-jacobi1d

/* read-only constant: 3.0 replicated over a full YMM register */
        .section .rodata
        .p2align 5
.Lc3:
        .double 3.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0
