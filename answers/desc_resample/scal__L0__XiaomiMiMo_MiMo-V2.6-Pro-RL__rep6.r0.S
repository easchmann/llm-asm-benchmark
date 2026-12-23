/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi.
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Strategy: broadcast a into a YMM register, process 4 doubles per
 * iteration with VEX-encoded packed operations, then finish with a
 * 2-double and (if needed) a 1-double tail.  All loads/stores are
 * allowed to be unaligned (vmovupd / vmovsd), so no alignment
 * assumption is made about x or about n.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4,,15
scal:
        .cfi_startproc

        testq   %rdi, %rdi                 /* n <= 0: nothing to do      */
        jle     .Ldone

        vmovddup %xmm0, %xmm2              /* xmm2 = (a, a)              */

        cmpq    $4, %rdi
        jb      .Lsmall                    /* fewer than 4 elements      */

        /* broadcast a to ymm2 = (a, a, a, a) */
        vinsertf128 $1, %xmm2, %ymm2, %ymm2

        movq    %rdi, %rax
        andq    $3, %rax                   /* rax = n % 4  (tail count)  */
        subq    %rax, %rdi                 /* rdi = n - n%4 (mult. of 4) */

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm0              /* load 4 doubles             */
        vmulpd  %ymm2, %ymm0, %ymm0        /* multiply by a              */
        vmovupd %ymm0, (%rsi)              /* store 4 doubles            */
        addq    $32, %rsi
        subq    $4, %rdi
        jne     .Lloop4

        vzeroupper                         /* avoid AVX/SSE penalty       */
        jmp     .Ltail

.Lsmall:
        movq    %rdi, %rax                 /* rax = n  (1..3 elements)   */

.Ltail:
        cmpq    $2, %rax
        jb      .Ltail1

        vmovupd (%rsi), %xmm0              /* 2 doubles                  */
        vmulpd  %xmm2, %xmm0, %xmm0
        vmovupd %xmm0, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax

.Ltail1:
        testq   %rax, %rax
        jz      .Ldone

        vmovsd  (%rsi), %xmm3              /* last single double         */
        vmulsd  %xmm2, %xmm3, %xmm3        /* xmm2 low 64 bits == a      */
        vmovsd  %xmm3, (%rsi)

.Ldone:
        ret

        .cfi_endproc
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
