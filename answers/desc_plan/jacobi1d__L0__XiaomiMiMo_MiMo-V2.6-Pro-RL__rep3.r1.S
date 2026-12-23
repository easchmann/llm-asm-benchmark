/*
 * jacobi1d.S  --  void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V (Linux), GNU assembler, AT&T syntax.
 * Uses AVX/AVX2 (256-bit) vector code for the bulk of each sweep and
 * scalar AVX loads/adds/divides for the remainder.  Leaf function: no
 * calls, no stack spills.
 *
 * Reference semantics:
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1])/3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1])/3.0;
 *   }
 * Elements 0 and n-1 of both arrays are never written.
 */

        .text

/*
 * ------------------------------------------------------------------
 * macro SWEEP s, d
 *
 *   s : register holding the base pointer of the source array
 *   d : register holding the base pointer of the destination array
 *
 *   implements:  for (i = 1; i < n-1; i++)
 *                    d[i] = (s[i-1] + s[i] + s[i+1]) / 3.0;
 *
 *   m = n-2 interior elements;  the first (m>>2) groups of 4 go through
 *   256-bit vectors, the last (m&3) elements go through the scalar tail.
 *
 *   Clobbers: %rdi, %rsi, %rdx, %rax, %rcx, xmm/ymm 0..3
 *   (all caller-saved registers, no stack use, no calls).
 *
 *   Note: VEX-encoded instructions here use the explicit three-operand
 *   form required by the assembler.
 * ------------------------------------------------------------------
 */
        .macro  SWEEP s, d

        leaq    8(\s), %rdi              /* rdi -> s[1]  (center element) */
        leaq    8(\d), %rsi              /* rsi -> d[1]                    */

        movq    %r13, %rdx
        subq    $2, %rdx                 /* rdx = m = n-2 interior elements */
        movq    %rdx, %rax
        shrq    $2, %rax                 /* rax = # of 4-element chunks     */
        andq    $3, %rdx
        movq    %rdx, %rcx               /* rcx = tail count 0..3           */

        /* ---------------- 256-bit vector loop ------------------------- */
        testq   %rax, %rax
        je      2f
1:
        vmovupd -8(%rdi), %ymm0          /* ymm0 = s[i-1 .. i+2]           */
        vmovupd  0(%rdi), %ymm1          /* ymm1 = s[i   .. i+3]           */
        vmovupd  8(%rdi), %ymm2          /* ymm2 = s[i+1 .. i+4]           */
        vaddpd  %ymm1, %ymm0, %ymm0      /* ymm0 = L + C                   */
        vaddpd  %ymm2, %ymm0, %ymm0      /* ymm0 = (L + C) + R  (C order)  */
        vdivpd  %ymm15, %ymm0, %ymm0     /* ymm0 = ymm0 / 3.0              */
        vmovupd %ymm0,  0(%rsi)          /* d[i .. i+3]                    */
        addq    $32, %rdi                /* next 4 source centers          */
        addq    $32, %rsi                /* next 4 destinations            */
        decq    %rax
        jne     1b
2:
        /* ---------------- scalar tail (0..3 elements) ----------------- */
        testq   %rcx, %rcx
        je      4f
3:
        vmovsd  -8(%rdi), %xmm0          /* xmm0 = s[i-1]                  */
        vmovsd   0(%rdi), %xmm1          /* xmm1 = s[i]                    */
        vmovsd   8(%rdi), %xmm2          /* xmm2 = s[i+1]                  */
        vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0 = L + C                   */
        vaddsd  %xmm2, %xmm0, %xmm0      /* xmm0 = (L + C) + R             */
        vdivsd  %xmm15, %xmm0, %xmm0     /* xmm0 = xmm0 / 3.0 (low lane)   */
        vmovsd  %xmm0,  0(%rsi)          /* d[i]                           */
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jne     3b
4:
        .endm

/* ================================================================== */

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r14               /* r14 = tsteps                   */
        movq    %rsi, %r13               /* r13 = n                        */
        movq    %rdx, %rbx               /* rbx  = A                       */
        movq    %rcx, %r12               /* r12  = B                       */

        /* n <= 2  => no interior elements (also guards bad n)           */
        cmpq    $2, %r13
        jle     .Lexit
        /* tsteps <= 0 => nothing to do (safety, contract says >= 1)     */
        testq   %r14, %r14
        jle     .Lexit

        /* ymm15 = [3.0 3.0 3.0 3.0]; xmm15 low lane = 3.0 for the tail  */
        vbroadcastsd .Lthree(%rip), %ymm15

        .p2align 4
.Ltstep:
        SWEEP   %rbx, %r12               /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
        SWEEP   %r12, %rbx               /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
        decq    %r14
        jne     .Ltstep

.Lexit:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

/* ------------------------------------------------------------------ */
        .section .rodata
        .align 8
.Lthree:
        .double 3.0
