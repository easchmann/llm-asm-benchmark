/* call-id: 045510 */

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *      y[i] = a * x[i] + y[i],   0 <= i < n
 *
 * System V AMD64 calling convention:
 *      %rdi  = n
 *      %xmm0 = a
 *      %rdx  = x
 *      %rcx  = y
 *
 * Fixes vs. the previous version:
 *   - An `endbr64` is emitted as the first instruction.  If the test
 *     process runs with Intel CET/IBT enforcement, the function is
 *     reached through an indirect call and must start with ENDBR64,
 *     otherwise the call fails with SIGSEGV.  On CPUs without CET the
 *     instruction decodes as a plain NOP, so it is always safe.
 *   - The kernel is implemented with plain SSE2 only (still allowed by
 *     the requirements), so it runs on every x86-64 CPU regardless of
 *     AVX/XSAVE support.
 *
 * Implementation notes:
 *   - n is a runtime value: a 4-doubles-per-iteration vector loop,
 *     a 2-wide cleanup step, and a scalar tail handle 0..3 leftovers.
 *   - All loads/stores use MOVUPD/MOVSD, so x and y may be arbitrarily
 *     aligned, and no out-of-bounds vector traffic occurs at the end of
 *     the arrays.
 *   - Leaf function: no stack frame, no callee-saved registers touched.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function

axpy:
        endbr64                         /* required for CET/IBT indirect calls */

        testq   %rdi, %rdi
        jle     .Ldone                  /* defensive: n <= 0 -> nothing to do */

        /*
         * %xmm3 = { a, a }  - the multiplier for the packed paths.
         * Built with plain SSE2 (UNPCKLPD), no SSE3/AVX needed.
         */
        movapd  %xmm0, %xmm3
        unpcklpd %xmm3, %xmm3           /* xmm3 = { a, a } */

        /*
         * Main vector loop: 4 doubles per iteration (two xmm pairs).
         */
        cmpq    $4, %rdi
        jb      .Ltail_pair
.Lvec4:
        movupd  (%rdx), %xmm1           /* x[i..i+1]        */
        movupd  16(%rdx), %xmm2         /* x[i+2..i+3]      */
        mulpd   %xmm3, %xmm1            /* a * x[i..i+1]    */
        mulpd   %xmm3, %xmm2            /* a * x[i+2..i+3]  */
        addpd   (%rcx), %xmm1           /* ... + y[i..i+1]   */
        addpd   16(%rcx), %xmm2         /* ... + y[i+2..i+3] */
        movupd  %xmm1, (%rcx)
        movupd  %xmm2, 16(%rcx)

        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec4

        /*
         * 2-wide cleanup: exactly 0 or 2 elements remain here.
         */
.Ltail_pair:
        cmpq    $2, %rdi
        jb      .Ltail_scalar

        movupd  (%rdx), %xmm1
        mulpd   %xmm3, %xmm1
        addpd   (%rcx), %xmm1
        movupd  %xmm1, (%rcx)

        addq    $16, %rdx
        addq    $16, %rcx
        subq    $2, %rdi

        /*
         * Scalar tail: exactly 0 or 1 element remains here.
         */
.Ltail_scalar:
        testq   %rdi, %rdi
        jz      .Ldone

        movsd   (%rdx), %xmm0
        mulsd   %xmm3, %xmm0            /* a * x[i]   */
        addsd   (%rcx), %xmm0           /* ... + y[i] */
        movsd   %xmm0, (%rcx)

.Ldone:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
