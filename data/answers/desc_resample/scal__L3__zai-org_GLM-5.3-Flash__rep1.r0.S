/* scal: x[i] *= a for all i, in place.
 * void scal(long n, double a, double *x)
 * SysV args: %rdi = n, %xmm0 = a, %rdx = x
 * Uses AVX (256-bit) for the bulk loop, scalar tail for the rest.
 * Unaligned moves are used, so no alignment prologue is needed.
 */
        .text
        .globl  scal
        .type   scal, @function

scal:
        /* r8 = walking pointer into x */
        movq    %rdx, %r8

        /* xmm0 = { a, a } broadcast */
        unpcklpd %xmm0, %xmm0

        /* number of full 4-element (32-byte) blocks */
        movq    %rdi, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        je      .Ltail

.Lvloop:
        vmovupd (%r8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        decq    %rax
        jne     .Lvloop

.Ltail:
        /* remainder: n mod 4 elements, processed one at a time */
        andq    $3, %rdi
        je      .Ldone

.Lremloop:
        vmulsd  (%r8), %xmm0, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        decq    %rdi
        jne     .Lremloop

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
