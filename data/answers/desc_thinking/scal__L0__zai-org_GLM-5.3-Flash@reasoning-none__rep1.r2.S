/*
 * scal.S — void scal(long n, double a, double *x)
 *
 * Computes   x[i] = a * x[i]   for i = 0 .. n-1, updating x in place.
 * Every element is read once and multiplied exactly once (IEEE-exact,
 * also correct for NaN/Inf inputs).
 *
 * System V AMD64 (Linux) arguments:
 *   n  -> rdi   (long, n >= 1, arbitrary runtime value)
 *   a  -> xmm0  (double)
 *   x  -> rsi   (double*, n elements, input and output)
 *
 * Strategy (AVX only — no AVX2-only encodings, no AVX-512,
 * no alignment or size assumptions, fully unaligned loads/stores):
 *   1. broadcast a into ymm0 = {a,a,a,a}
 *   2. main loop: 4 doubles per iteration (vmovupd / vmulpd / vmovupd)
 *   3. scalar tail (vmulsd) for the remaining (n mod 4) elements
 *   4. vzeroupper before returning.
 *
 * Every memory access stays inside [x, x + 8*n):
 *   - the vector loop covers exactly n - (n mod 4) elements,
 *   - the scalar tail covers exactly (n mod 4) elements.
 */
        .text
        .p2align 4
        .globl scal
        .type scal, @function
scal:
        /*
         * Broadcast the multiplier to all lanes of ymm0 using plain
         * AVX instructions only:
         *   vmovddup:    xmm0 = {a, a}   (duplicate low double)
         *   vinsertf128: ymm0 = {a, a, a, a}
         * The low 128 bits of ymm0 (still visible as xmm0) keep {a, a},
         * so xmm0 can be reused for the scalar tail.
         */
        vmovddup    %xmm0, %xmm0
        vinsertf128 $1, %xmm0, %ymm0, %ymm0

        /*
         * rcx = x + 8 * (n - (n mod 4)):
         * one-past-the-end byte address of the vector-processed part.
         * rdi (n) is not modified until the tail count is taken.
         */
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* clear low two bits: n mod 4 */
        salq    $3, %rcx                /* elements -> bytes */
        addq    %rsi, %rcx

        movq    %rsi, %rdx              /* rdx = current byte pointer */

.Lloop:
        vmovupd (%rdx), %ymm1           /* load 4 doubles */
        vmulpd  %ymm0, %ymm1, %ymm1     /* multiply by a */
        vmovupd %ymm1, (%rdx)           /* store back */
        addq    $32, %rdx
        cmpq    %rcx, %rdx
        jne     .Lloop                  /* until rdx reaches end pointer */

        /*
         * Scalar tail: the remaining (n mod 4) = (n & 3) elements,
         * 0..3 of them, starting at byte address rcx.
         */
        andl    $3, %edi
        jz      .Ldone
.Ltail:
        vmulsd  (%rcx), %xmm0, %xmm1    /* xmm1 = a * x[...] */
        vmovsd  %xmm1, (%rcx)           /* store back */
        addq    $8, %rcx
        decl    %edi
        jne     .Ltail

.Ldone:
        vzeroupper
        ret

        .size scal, .-scal

        .section .note.GNU-stack,"",@progbits
