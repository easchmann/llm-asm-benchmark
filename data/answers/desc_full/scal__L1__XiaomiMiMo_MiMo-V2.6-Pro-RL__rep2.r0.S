        .file   "scal.S"
        .text

/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n  -> %rdi
 *                      a  -> %xmm0
 *                      x  -> %rsi
 *
 * computes:  for (i = 0; i < n; i++) x[i] = a * x[i];
 */

        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi            /* n <= 0 ?                    */
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm1     /* ymm1 = [a, a, a, a]         */

        movq    %rdi, %rcx
        movq    %rsi, %rax            /* rax = running pointer       */
        cmpq    $8, %rdi
        jb      .Ltail

        /* ---- main vector loop: 8 doubles (2 x ymm) per iteration ---- */
        movq    %rdi, %rcx
        andq    $7, %rdi              /* rdi = tail element count    */
        shrq    $3, %rcx              /* rcx = number of 8-blocks    */

        .p2align 4
.Lvec8:
        vmovupd (%rax),   %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2,    (%rax)
        vmovupd %ymm3, 32(%rax)
        addq    $64, %rax
        decq    %rcx
        jnz     .Lvec8

        /* ---- here rax points at the first remaining element,
                rdi = number of remaining elements (0..7) ---- */

.Ltail:
        cmpq    $4, %rdi
        jb      .Lscalar

        vmovupd (%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2,  (%rax)
        addq    $32, %rax
        subq    $4, %rdi

        /* ---- scalar tail (0..3 elements) ---- */
.Lscalar:
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lscalar_loop:
        vmulsd  (%rax), %xmm0, %xmm2
        vmovsd  %xmm2, (%rax)
        addq    $8, %rax
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper                    /* avoid SSE-AVX transition penalty in caller */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
