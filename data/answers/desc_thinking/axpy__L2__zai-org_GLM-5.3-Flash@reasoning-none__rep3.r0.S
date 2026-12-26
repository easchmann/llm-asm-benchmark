/* call-id: 017037 */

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
 * Implementation notes:
 *   - n is a runtime value: a scalar peel loop aligns the x pointer to
 *     32 bytes, a 4-wide AVX loop processes 4 doubles per iteration and
 *     a scalar tail finishes the remaining 0..3 elements.
 *   - All loads/stores use VMOVUPD/VMOVSD, so any alignment of x and y
 *     works; the peel is purely a performance optimization.
 *   - Plain AVX1 instructions only (no AVX-512, no FMA, no calls).
 *   - Leaf function: no stack frame, no callee-saved registers touched.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function

axpy:
        test    %rdi, %rdi
        jle     .Ldone                  /* defensive: n <= 0 -> nothing to do */

        /*
         * %ymm4 = { a, a, a, a }.
         * Built with plain AVX1 (VMOVDDUP + VINSERTF128) instead of the
         * AVX2-only register form of VBROADCASTSD.  The low lane of
         * %xmm4 then doubles as the scalar multiplier for the peel and
         * tail loops, so %xmm0 can be used as scratch below.
         */
        vmovddup        %xmm0, %xmm0            /* %xmm0 = { a, a }        */
        vinsertf128     $1, %xmm0, %ymm0, %ymm4 /* %ymm4 = { a, a, a, a }  */

        /*
         * Scalar peel: process one element at a time while x is not
         * 32-byte aligned.  If x is not even 8-byte aligned it can never
         * reach a 32-byte boundary in 8-byte steps, so skip straight to
         * the unaligned-safe vector path in that case.
         */
.Lpeel:
        test    $7, %rdx
        jne     .Lentry
        test    $31, %rdx
        jz      .Lentry

        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0     /* a * x[0]       */
        vaddsd  (%rcx), %xmm0, %xmm0    /* ... + y[0]     */
        vmovsd  %xmm0, (%rcx)           /* y[0] = result  */

        add     $8, %rdx
        add     $8, %rcx
        dec     %rdi
        jz      .Ldone                  /* ran out of elements while peeling */
        jmp     .Lpeel

        /*
         * Main loop: 4 doubles per iteration.
         */
.Lentry:
        cmp     $4, %rdi
        jb      .Ltail
.Lvec4:
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1     /* a * x[i..i+3]   */
        vaddpd  (%rcx), %ymm1, %ymm1    /* ... + y[i..i+3] */
        vmovupd %ymm1, (%rcx)

        add     $32, %rdx
        add     $32, %rcx
        sub     $4, %rdi
        cmp     $4, %rdi
        jae     .Lvec4

        /*
         * Scalar tail: the remaining 0..3 elements.
         */
.Ltail:
        test    %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        add     $8, %rdx
        add     $8, %rcx
        dec     %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
