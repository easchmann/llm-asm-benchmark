/*
 * jacobi1d.S — Jacobi-1D kernel: repeated 3-point averaging of two arrays.
 *
 * C semantics being implemented:
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *   {
 *       for (long t = 0; t < tsteps; t++) {
 *           for (long i = 1; i < n - 1; i++)
 *               B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *           for (long i = 1; i < n - 1; i++)
 *               A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *       }
 *   }
 *
 * Notes:
 *   - GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *   - Vectorised with AVX (4 doubles per YMM, unaligned accesses); the last
 *     0..3 interior elements use a VEX scalar remainder loop, so any runtime
 *     n >= 3 and tsteps >= 1 are supported.
 *   - FIX: the vector loops are now guarded with "mvec == 0 -> skip".  For
 *     tiny n (3..5) there are zero full 4-element blocks; without the guard
 *     the bottom-tested loop still ran one block and wrote out of bounds.
 *   - Every element keeps the scalar evaluation order
 *     ((x[i-1] + x[i]) + x[i+1]) / 3.0  (sum left-to-right, then divide),
 *     i.e. results are bit-for-bit identical to the plain C loop.
 *   - During one pass only the source array is read and only the
 *     destination array is written, so the overlapping vector load/store
 *     windows are safe.  A and B do not overlap (given).
 *   - A[0], A[n-1], B[0], B[n-1] are never written (fixed boundaries);
 *     the maximum element index touched is n-1 (loads) / n-2 (stores).
 *   - No function calls, no AVX-512.  YMM0-2 and YMM15 (constant) are used,
 *     all of which are caller-saved; the callee-saved integer registers
 *     used here are saved/restored.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4

jacobi1d:
        /* inputs: rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r12              /* %r12: time steps still to do */
        movq    %rsi, %rbp
        subq    $2, %rbp                /* %rbp: m = n - 2 interior els */
        movq    %rbp, %rbx
        andq    $-4, %rbx               /* %rbx: mvec = m & ~3 (full blocks) */
        movq    %rdx, %r13              /* %r13: A                      */
        movq    %rcx, %r14              /* %r14: B                      */

        vbroadcastsd .Lthree(%rip), %ymm15      /* ymm15 = {3.0 x4}     */

        testq   %r12, %r12
        jz      .Ldone                  /* defensive: tsteps == 0       */
        testq   %rbp, %rbp
        jle     .Ldone                  /* defensive: no interior       */

.Ltimestep:
        /*
         * Pass 1:  B[j+1] = (A[j] + A[j+1] + A[j+2]) / 3.0
         *          for j = 0 .. m-1    (=> B[1 .. n-2])
         * Vector part: blocks of 4, j = 0, 4, ..., mvec-4.
         * Skipped entirely when mvec == 0 (n = 3..5).
         */
        xorl    %ecx, %ecx              /* j = 0                        */
        testq   %rbx, %rbx
        jz      .Lb_tail                /* no full block -> scalar only */
.Lb_vec:
        vmovupd (%r13,%rcx,8), %ymm0            /* A[j .. j+3]           */
        vaddpd  8(%r13,%rcx,8), %ymm0, %ymm0    /* + A[j+1 .. j+4]       */
        vaddpd  16(%r13,%rcx,8), %ymm0, %ymm0   /* + A[j+2 .. j+5]       */
        vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0                 */
        vmovupd %ymm0, 8(%r14,%rcx,8)           /* -> B[j+1 .. j+4]      */
        addq    $4, %rcx
        cmpq    %rbx, %rcx
        jl      .Lb_vec

        /* Scalar remainder of pass 1: j = mvec .. m-1 (0..3 elements). */
.Lb_tail:
        movq    %rbx, %r8               /* j = mvec                     */
        movq    %rbp, %rcx
        andl    $3, %ecx                /* count = m & 3                */
        je      .La_vec
.Lb_scalar:
        vmovsd  (%r13,%r8,8), %xmm0             /* A[j]                  */
        vmovsd  8(%r13,%r8,8), %xmm1            /* A[j+1]                */
        vmovsd  16(%r13,%r8,8), %xmm2           /* A[j+2]                */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0            /* / 3.0                 */
        vmovsd  %xmm0, 8(%r14,%r8,8)            /* -> B[j+1]             */
        incq    %r8
        decl    %ecx
        jne     .Lb_scalar

        /*
         * Pass 2:  A[j+1] = (B[j] + B[j+1] + B[j+2]) / 3.0
         *          for j = 0 .. m-1, using the B values written in pass 1.
         */
.La_vec:
        xorl    %ecx, %ecx
        testq   %rbx, %rbx
        jz      .La_tail                /* no full block -> scalar only */
.La_vloop:
        vmovupd (%r14,%rcx,8), %ymm0            /* B[j .. j+3]           */
        vaddpd  8(%r14,%rcx,8), %ymm0, %ymm0    /* + B[j+1 .. j+4]       */
        vaddpd  16(%r14,%rcx,8), %ymm0, %ymm0   /* + B[j+2 .. j+5]       */
        vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0                 */
        vmovupd %ymm0, 8(%r13,%rcx,8)           /* -> A[j+1 .. j+4]      */
        addq    $4, %rcx
        cmpq    %rbx, %rcx
        jl      .La_vloop

        /* Scalar remainder of pass 2. */
.La_tail:
        movq    %rbx, %r8
        movq    %rbp, %rcx
        andl    $3, %ecx
        je      .Lstep_done
.La_scalar:
        vmovsd  (%r14,%r8,8), %xmm0             /* B[j]                  */
        vmovsd  8(%r14,%r8,8), %xmm1            /* B[j+1]                */
        vmovsd  16(%r14,%r8,8), %xmm2           /* B[j+2]                */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0            /* / 3.0                 */
        vmovsd  %xmm0, 8(%r13,%r8,8)            /* -> A[j+1]             */
        incq    %r8
        decl    %ecx
        jne     .La_scalar

.Lstep_done:
        decq    %r12
        jne     .Ltimestep

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
