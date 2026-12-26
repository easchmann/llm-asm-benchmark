/*
 * jacobi1d – AVX (256-bit) implementation of a 1-D Jacobi relaxation
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
 *
 * Per time step:
 *   1) for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   2) for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * Element 0 and n-1 of both arrays are read but never written.
 * The arithmetic order ((left + centre) + right) / 3.0 is preserved
 * exactly as in the scalar reference (no FMA, no reassociation).
 *
 * Vectorised with AVX ymm registers (4 doubles / iteration) plus a
 * 0..3 element scalar tail.  Unaligned loads/stores are used throughout
 * (only 8-byte alignment of A and B is guaranteed).
 * No functions are called, no stack frame is built, no callee-saved
 * registers are touched.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        /* --- guards ---------------------------------------------- */
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone
        cmpq    $2, %rsi                /* n <= 2    -> no interior points */
        jle     .Ldone

        /* --- counts ---------------------------------------------- */
        movq    %rsi, %r8
        subq    $2, %r8                 /* r8 = m = n - 2   (>= 1)       */
        movq    %r8, %r9
        andq    $3, %r9                 /* r9 = r = m & 3   (tail count) */
        shrq    $2, %r8                 /* r8 = p = m >> 2  (chunk cnt)  */

        /* --- constant 3.0 broadcast into ymm3 -------------------- */
        vbroadcastsd .Lc3(%rip), %ymm3

        /* ================= time loop ============================= */
.Ltloop:

        /* ---------- sweep 1: A -> B ----------------------------- */
        leaq    8(%rdx), %rax           /* scur = &A[1]                 */
        leaq    8(%rcx), %r10           /* dcur = &B[1]                 */

        movq    %r8, %r11
        testq   %r11, %r11
        jz      .Lv1end
.Lv1:
        vmovupd -8(%rax), %ymm0         /* A[i-1 .. i+2]  (left)        */
        vmovupd 8(%rax),  %ymm2         /* A[i+1 .. i+4]  (right)       */
        vmovupd (%rax),   %ymm1         /* A[i   .. i+3]  (centre)      */
        vaddpd  %ymm0, %ymm1, %ymm0     /* left + centre                */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + right                      */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                        */
        vmovupd %ymm0, (%r10)           /* -> B[i .. i+3]               */
        addq    $32, %rax
        addq    $32, %r10
        decq    %r11
        jnz     .Lv1
.Lv1end:

        movq    %r9, %r11
        testq   %r11, %r11
        jz      .Ls1end
.Ls1:
        vmovsd  -8(%rax), %xmm0         /* A[i-1]                       */
        vmovsd  8(%rax),  %xmm2         /* A[i+1]                       */
        vmovsd  (%rax),   %xmm1         /* A[i]                         */
        vaddsd  %xmm0, %xmm1, %xmm0     /* left + centre                */
        vaddsd  %xmm2, %xmm0, %xmm0     /* + right                      */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                        */
        vmovsd  %xmm0, (%r10)           /* -> B[i]                      */
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .Ls1
.Ls1end:

        /* ---------- sweep 2: B -> A ----------------------------- */
        leaq    8(%rcx), %rax           /* scur = &B[1]                 */
        leaq    8(%rdx), %r10           /* dcur = &A[1]                 */

        movq    %r8, %r11
        testq   %r11, %r11
        jz      .Lv2end
.Lv2:
        vmovupd -8(%rax), %ymm0         /* B[i-1 .. i+2]                */
        vmovupd 8(%rax),  %ymm2         /* B[i+1 .. i+4]                */
        vmovupd (%rax),   %ymm1         /* B[i   .. i+3]                */
        vaddpd  %ymm0, %ymm1, %ymm0     /* left + centre                */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + right                      */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                        */
        vmovupd %ymm0, (%r10)           /* -> A[i .. i+3]               */
        addq    $32, %rax
        addq    $32, %r10
        decq    %r11
        jnz     .Lv2
.Lv2end:

        movq    %r9, %r11
        testq   %r11, %r11
        jz      .Ls2end
.Ls2:
        vmovsd  -8(%rax), %xmm0         /* B[i-1]                       */
        vmovsd  8(%rax),  %xmm2         /* B[i+1]                       */
        vmovsd  (%rax),   %xmm1         /* B[i]                         */
        vaddsd  %xmm0, %xmm1, %xmm0     /* left + centre                */
        vaddsd  %xmm2, %xmm0, %xmm0     /* + right                      */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                        */
        vmovsd  %xmm0, (%r10)           /* -> A[i]                      */
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .Ls2
.Ls2end:

        /* ---------- next time step ------------------------------ */
        decq    %rdi
        jnz     .Ltloop

        vzeroupper

.Ldone:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lc3:   .double 3.0

        .section .note.GNU-stack,"",@progbits
