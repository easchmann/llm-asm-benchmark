/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * Computes, in place:   y[i] = y[i] + a * x[i]    for i = 0 .. n-1
 *
 * Calling convention (System V AMD64 ABI):
 *     rdi  = n            (long)
 *     xmm0 = a            (double)
 *     rsi  = x            (const double *)
 *     rdx  = y            (double *)
 *
 * Implementation notes:
 *   - Uses SSE2 only (guaranteed to exist on every x86-64 CPU) in a
 *     2-wide vector loop over 4 doubles per iteration (2 registers),
 *     with unaligned loads/stores so no alignment precondition is
 *     required on x or y.
 *   - A scalar loop handles the remaining n % 4 elements.
 *   - No stack frame and no callee-saved registers are touched, so the
 *     function is a leaf with zero call overhead.
 *   - x and y are known not to overlap, so loads of x may be freely
 *     interleaved with stores to y.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* Reject n <= 0 (defensive; the contract says n >= 1). */
        testq   %rdi, %rdi
        jle     .Ldone

        /* Broadcast the scalar a into both double lanes of xmm5. */
        movapd  %xmm0, %xmm5
        unpcklpd %xmm5, %xmm5           /* xmm5 = (a, a) */

        /* Split n into: rcx = n % 4 (scalar tail), r8 = n & ~3 (vector part). */
        movq    %rdi, %rcx
        andq    $3, %rcx
        movq    %rdi, %r8
        subq    %rcx, %r8               /* r8 = number of elements in vector loop */
        jz      .Lscalar_head

        .p2align 4
.Lvec_loop:
        movupd  (%rsi),      %xmm0      /* x[i + 0] , x[i + 1] */
        movupd  16(%rsi),    %xmm1      /* x[i + 2] , x[i + 3] */
        movupd  (%rdx),      %xmm2      /* y[i + 0] , y[i + 1] */
        movupd  16(%rdx),    %xmm3      /* y[i + 2] , y[i + 3] */

        mulpd   %xmm5, %xmm0
        mulpd   %xmm5, %xmm1
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1

        movupd  %xmm0, (%rdx)
        movupd  %xmm1, 16(%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r8
        jnz     .Lvec_loop

        /* Scalar remainder: rcx = n % 4 elements (0..3). */
.Lscalar_head:
        testq   %rcx, %rcx
        jz      .Ldone

.Lscalar_loop:
        movsd   (%rsi), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Lscalar_loop

.Ldone:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
