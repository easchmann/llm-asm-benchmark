/* atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V AMD64 ABI, GNU assembler (AT&T syntax), x86-64 Linux.
 *
 *   A  : m x n matrix, row-major, element (i,j) at A[i*n + j]
 *   x  : n doubles
 *   y  : n doubles (output, initialized here)
 *   tmp: m doubles (scratch)
 *
 * Register homes after the prologue:
 *   rdi = rows remaining (m counted down)
 *   rbx = n                       r12 = x
 *   r13 = y                       r14 = base of current row of A
 *   r15 = &tmp[i]
 * Scratch: rax = running A-row pointer, rcx = running x/y pointer,
 *          r8 = vector iterations left, r9 free.
 * ymm0 = dot accumulator, xmm0 = scalar dot d, ymm7 = broadcast of d,
 * xmm8 = 2-lane broadcast of d, xmm4/xmm6 = dot tail products,
 * ymm15 = zero.
 *
 * Main loops use 256-bit AVX, tails use VEX-128 (SSE2) forms; all data
 * accesses are unaligned and stay strictly inside the arrays.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* n                */
        movq    %rcx, %r12              /* x                */
        movq    %r8,  %r13              /* y                */
        movq    %rdx, %r14              /* A -> current row */
        movq    %r9,  %r15              /* tmp -> &tmp[i]   */
        /* rdi = m = rows remaining */

/* ---------------- Phase 0: zero y[0 .. n-1] ------------------------------ */
        vxorpd  %ymm15, %ymm15, %ymm15
        movq    %r13, %rcx
        movq    %rbx, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm15, (%rcx)
        addq    $32, %rcx
        decq    %r8
        jnz     .Lzero_vec
.Lzero_tail:
        testb   $2, %bl
        jz      .Lzero_1
        vmovupd %xmm15, (%rcx)
        addq    $16, %rcx
.Lzero_1:
        testb   $1, %bl
        jz      .Lzero_done
        vmovsd  %xmm15, (%rcx)
.Lzero_done:

/* ---------------- Outer loop over rows: i = 0 .. m-1 (do-while) --------- */
        .p2align 4
.Lrow:

/* ---- Loop 1a: tmp[i] = sum_j A[i*n+j] * x[j] --------------------------- */
        movq    %r14, %rax
        movq    %r12, %rcx
        movq    %rbx, %r8
        shrq    $2, %r8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm4, %xmm4, %xmm4     /* 2-lane tail product */
        vxorpd  %xmm6, %xmm6, %xmm6     /* 1-lane tail product */
        testq   %r8, %r8
        jz      .Ldot_tail
.Ldot_vec:
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r8
        jnz     .Ldot_vec
.Ldot_tail:
        testb   $2, %bl
        jz      .Ldot_1
        vmovupd (%rax), %xmm1
        vmovupd (%rcx), %xmm2
        vmulpd  %xmm2, %xmm1, %xmm4
        addq    $16, %rax
        addq    $16, %rcx
.Ldot_1:
        testb   $1, %bl
        jz      .Ldot_red
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm6

/* Reduce the four lanes and the 4/2/1-step tails to the scalar d in xmm0. */
.Ldot_red:
        vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1            */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [:, :] = (a0+a2, a1+a3)          */
        vaddpd  %xmm4, %xmm0, %xmm0     /* fold the 2-wide tail             */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* lane1 -> lane0                   */
        vaddsd  %xmm1, %xmm0, %xmm0     /* d = lane0 + lane1                */
        vaddsd  %xmm6, %xmm0, %xmm0     /* fold the 1-wide tail             */

        vmovsd  %xmm0, (%r15)           /* tmp[i] = d                       */

/* ---- Loop 1b: y[j] += A[i*n+j] * tmp[i] -------------------------------- */
        vbroadcastsd (%r15), %ymm7      /* ymm7 = [d d d d]                 */
        vunpcklpd %xmm0, %xmm0, %xmm8   /* xmm8 = [d d]                     */
        movq    %r14, %rax
        movq    %r13, %rcx
        movq    %rbx, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Laxpy_tail
.Laxpy_vec:
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r8
        jnz     .Laxpy_vec
.Laxpy_tail:
        testb   $2, %bl
        jz      .Laxpy_1
        vmovupd (%rax), %xmm1
        vmovupd (%rcx), %xmm2
        vmulpd  %xmm8, %xmm1, %xmm1
        vaddpd  %xmm2, %xmm1, %xmm1
        vmovupd %xmm1, (%rcx)
        addq    $16, %rax
        addq    $16, %rcx
.Laxpy_1:
        testb   $1, %bl
        jz      .Lrow_next
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)

/* ---- next row ---------------------------------------------------------- */
.Lrow_next:
        addq    $8, %r15                /* &tmp[i+1]                        */
        leaq    (%r14,%rbx,8), %r14     /* next row: row stride = 8*n bytes */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
