/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   n  -> rdi
 *   a  -> xmm0
 *   x  -> rdx
 *
 * Multiplies all n elements of x by a, in place.
 * Uses AVX (256-bit vector loop, 128-bit and scalar tails).
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        /* Broadcast a across all 4 lanes of ymm1 (also fills both xmm1 lanes). */
        vbroadcastsd    %xmm0, %ymm1

        cmpq    $4, %rdi
        jb      .Ltail                  /* fewer than 4 elements */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4  (n >= 4  =>  rcx >= 1) */
        andq    $3, %rdi                /* rdi = n % 4  (leftover elements)   */

        .p2align 4
.Lloop4:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop4

.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone

        cmpq    $2, %rdi
        jb      .Lone

        /* two doubles left */
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rdx)
        addq    $16, %rdx
        subq    $2, %rdi

.Lone:
        testq   %rdi, %rdi
        jz      .Ldone

        /* one double left */
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
