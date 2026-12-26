/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * - Interior elements 1 .. n-2 are written; A[0], A[n-1], B[0], B[n-1] are
 *   never touched.
 * - Summation order ((a+b)+c)/3.0 matches the C source exactly (real
 *   division, not reciprocal multiplication), so results are bit identical.
 * - Each sweep is vectorised with AVX (4 doubles per vector), with a scalar
 *   tail for the remaining 1..3 elements.
 * - Memory reads in sweep 1 reach at most index n-1 of A (read-only
 *   boundary), in sweep 2 at most index n-1 of B; all such reads happen
 *   before any write of the corresponding sweep, so no read/write hazard.
 *
 * Register usage: rdi = time step counter, rsi = n, rdx = A, rcx = B,
 * rax/r8/r9/r10/r11 = scratch, ymm15 = [3.0 3.0 3.0 3.0].
 * No stack usage, no calls, no callee-saved registers.
 */

        .file   "jacobi1d.S"
        .text

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        test    %rdi, %rdi                 # tsteps <= 0 -> nothing to do
        jle     .Ldone
        cmp     $3, %rsi                   # n >= 3 normally; guard anyway
        jl      .Ldone

        vbroadcastsd .Lthree(%rip), %ymm15 # ymm15 = [3 3 3 3]

        .p2align 4
.Ltime:
        /* ================= sweep 1:  B = stencil(A) ================= */
        lea     -2(%rsi), %r10              # m = n-2 (interior count)
        shr     $2, %r10                    # k = m/4 vector chunks
        mov     %rdx, %r11                  # p_prev = &A[i-1], i = 1
        lea     8(%rdx), %r8                # p_cur  = &A[i]
        lea     16(%rdx), %r9               # p_next = &A[i+1]
        lea     8(%rcx), %rax               # dst    = &B[i]
        test    %r10, %r10
        jz      .L1_tail

        .p2align 4
.L1_vec:
        vmovupd (%r11), %ymm0               # A[i-1 .. i+2]
        vmovupd (%r8),  %ymm1               # A[i   .. i+3]
        vmovupd (%r9),  %ymm2               # A[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3         # (a + b) + c
        vdivpd  %ymm15, %ymm3, %ymm3        # / 3.0
        vmovupd %ymm3, (%rax)               # B[i .. i+3]
        add     $32, %r11
        add     $32, %r8
        add     $32, %r9
        add     $32, %rax
        dec     %r10
        jnz     .L1_vec

.L1_tail:                                   # pointers already at i = 1+4k
        lea     -2(%rsi), %r10
        and     $3, %r10                    # r = m % 4
        jz      .L1_done

        .p2align 4
.L1_scalar:
        vmovsd  (%r11), %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  (%r9), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %r11
        add     $8, %r8
        add     $8, %r9
        add     $8, %rax
        dec     %r10
        jnz     .L1_scalar
.L1_done:

        /* ================= sweep 2:  A = stencil(B) ================= */
        lea     -2(%rsi), %r10
        shr     $2, %r10
        mov     %rcx, %r11                  # p_prev = &B[i-1], i = 1
        lea     8(%rcx), %r8                # p_cur  = &B[i]
        lea     16(%rcx), %r9               # p_next = &B[i+1]
        lea     8(%rdx), %rax               # dst    = &A[i]
        test    %r10, %r10
        jz      .L2_tail

        .p2align 4
.L2_vec:
        vmovupd (%r11), %ymm0
        vmovupd (%r8),  %ymm1
        vmovupd (%r9),  %ymm2
        vaddpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vdivpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)
        add     $32, %r11
        add     $32, %r8
        add     $32, %r9
        add     $32, %rax
        dec     %r10
        jnz     .L2_vec

.L2_tail:
        lea     -2(%rsi), %r10
        and     $3, %r10
        jz      .L2_done

        .p2align 4
.L2_scalar:
        vmovsd  (%r11), %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  (%r9), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %r11
        add     $8, %r8
        add     $8, %r9
        add     $8, %rax
        dec     %r10
        jnz     .L2_scalar
.L2_done:

        dec     %rdi                        # next time step
        jnz     .Ltime

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
