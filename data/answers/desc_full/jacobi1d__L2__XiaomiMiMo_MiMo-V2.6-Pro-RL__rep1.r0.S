/*
 * jacobi1d -- 3-point Jacobi stencil, x86-64 (AVX).
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:   rdi = tsteps   rsi = n   rdx = A   rcx = B
 *
 * Each timestep does two sweeps (they must stay separate, the second one
 * reads the values produced by the first):
 *
 *      B[i] = (A[i-1] + A[i] + A[i+1]) / 3        1 <= i <= n-2
 *      A[i] = (B[i-1] + B[i] + B[i+1]) / 3        1 <= i <= n-2
 *
 * Only the interior points 1 .. n-2 are written; the boundary elements
 * 0 and n-1 of both arrays are left untouched.
 *
 * Implementation: the interior is streamed with 256-bit vectors (4 doubles),
 * the (at most 3) leftover points are handled with scalar code.  All data is
 * accessed with unaligned moves, so the buffers may have any alignment.
 *
 * The arithmetic is bit-identical to the straight C implementation:
 * every element is formed as ((x0 + x1) + x2) and then really *divided*
 * (vdivpd/vdivsd), so no rounding difference is introduced.
 *
 * Only caller-saved registers are used, so there is no stack frame.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4

jacobi1d:
        /* Defensive bail-out (the spec guarantees n >= 3, tsteps >= 1). */
        cmpq    $3, %rsi
        jl      .Lret
        testq   %rdi, %rdi
        jle     .Lret

        /* ymm3 <- [3.0, 3.0, 3.0, 3.0]; its low lane is also used as scalar. */
        vmovupd .LC_three(%rip), %ymm3

        /*
         * r8 = q = (n-2)/4   vector iterations per sweep
         * r9 = r = (n-2)%4   scalar iterations per sweep
         * (both depend only on n, so they are computed once)
         */
        leaq    -2(%rsi), %rax          /* rax = n-2 = number of interior pts */
        movq    %rax, %r8
        shrq    $2, %r8                 /* q                                */
        andq    $3, %rax                /* r                                */
        movq    %rax, %r9

        .p2align 4
.Ltstep:
        /* ============== sweep 1:  B[i] = f(A, i) ============== */
        leaq    8(%rdx), %r10           /* r10 = &A[1]                      */
        leaq    8(%rcx), %r11           /* r11 = &B[1]                      */
        movq    %r8, %rax
        testq   %rax, %rax
        jz      .Ls1_tail

        .p2align 4
.Ls1_vec:                               /* handles i, i+1, i+2, i+3          */
        vmovupd -8(%r10), %ymm0         /* A[i-1 .. i+2]                    */
        vmovupd  0(%r10), %ymm1         /* A[i   .. i+3]                    */
        vmovupd  8(%r10), %ymm2         /* A[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0     /* A[i-1]+A[i]                     */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + A[i+1]                        */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                           */
        vmovupd %ymm0, (%r11)           /* -> B[i .. i+3]                   */
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Ls1_vec

.Ls1_tail:
        movq    %r9, %rax
        testq   %rax, %rax
        jz      .Ls1_done
.Ls1_tail_lp:
        vmovsd  -8(%r10), %xmm0         /* A[i-1]                           */
        vaddsd   0(%r10), %xmm0, %xmm0  /* + A[i]                          */
        vaddsd   8(%r10), %xmm0, %xmm0  /* + A[i+1]                        */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                           */
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ls1_tail_lp
.Ls1_done:

        /* ============== sweep 2:  A[i] = f(B, i) ============== */
        leaq    8(%rcx), %r10           /* r10 = &B[1]                      */
        leaq    8(%rdx), %r11           /* r11 = &A[1]                      */
        movq    %r8, %rax
        testq   %rax, %rax
        jz      .Ls2_tail

        .p2align 4
.Ls2_vec:
        vmovupd -8(%r10), %ymm0         /* B[i-1 .. i+2]                    */
        vmovupd  0(%r10), %ymm1         /* B[i   .. i+3]                    */
        vmovupd  8(%r10), %ymm2         /* B[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)           /* -> A[i .. i+3]                   */
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Ls2_vec

.Ls2_tail:
        movq    %r9, %rax
        testq   %rax, %rax
        jz      .Ls2_done
.Ls2_tail_lp:
        vmovsd  -8(%r10), %xmm0
        vaddsd   0(%r10), %xmm0, %xmm0
        vaddsd   8(%r10), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ls2_tail_lp
.Ls2_done:

        /* next timestep */
        decq    %rdi
        jnz     .Ltstep

.Lret:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC_three:
        .double 3.0, 3.0, 3.0, 3.0
        .byte   0                       /* padding: keep the symbol off the
                                           very end of the section so that the
                                           rip-relative reference relocates
                                           cleanly                        */

        .section .note.GNU-stack,"",@progbits
