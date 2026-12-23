/* void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i in [0, n).
 *
 * System V AMD64 calling convention:
 *   %rdi  = n         (number of elements, n >= 1)
 *   %xmm0 = a         (scalar, double in low 64 bits)
 *   %rdx  = x         (pointer to array of doubles, in/out)
 */
        .text
        .globl  scal
        .type   scal, @function
scal:
        /* %r8 = running pointer into x */
        movq    %rdx, %r8
        /* %r9 = one-past-the-end pointer: x + n */
        leaq    (%rdx,%rdi,8), %r9
        /* %rcx = n % 4 : number of leading scalar elements */
        movl    %edi, %ecx
        andl    $3, %ecx
        /* Broadcast the scalar a to all 4 double lanes of %ymm0 */
        vbroadcastsd %xmm0, %ymm0

        /* ---- scalar tail for the first (n % 4) elements ---- */
        testq   %rcx, %rcx
        jz      .Lvec
.Lscalar:
        vmulsd  (%r8), %xmm0, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        decq    %rcx
        jnz     .Lscalar

        /* ---- vector loop: 4 doubles per iteration ---- */
.Lvec:
        cmpq    %r9, %r8
        jae     .Ldone
.Lvecloop:
        vmovupd (%r8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        cmpq    %r9, %r8
        jb      .Lvecloop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
