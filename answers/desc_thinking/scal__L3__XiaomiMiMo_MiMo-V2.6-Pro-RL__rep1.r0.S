/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rdx
 *
 *  Computes x[i] = a * x[i] for i = 0..n-1 (in place).
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux.
 *  Uses AVX2 (no AVX-512).  Calls no other function.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* keep a broadcast in ymm4; xmm4 lane 0 still holds a for scalars */
        vbroadcastsd   %xmm0, %ymm4           /* ymm4 = a a a a            */
        movq           %rdx, %rax             /* rax = running pointer      */

        cmpq           $8, %rdi
        jl             .Lsmall                /* n < 8: only the tail path  */

        /*
         * Main loop: 8 doubles (2 x 256 bits) per iteration.
         * Unaligned stores/loads: works for any pointer and any n.
         */
        .p2align 4
.Lloop8:
        vmovupd        (%rax), %ymm0
        vmovupd        32(%rax), %ymm1
        vmulpd         %ymm4, %ymm0, %ymm0    /* ymm0 = a * x[..]          */
        vmulpd         %ymm4, %ymm1, %ymm1
        vmovupd        %ymm0, (%rax)
        vmovupd        %ymm1, 32(%rax)
        addq           $64, %rax
        subq           $8, %rdi
        cmpq           $8, %rdi
        jge            .Lloop8

.Lsmall:
        testq          %rdi, %rdi
        jle            .Ldone                 /* nothing left               */

        cmpq           $4, %rdi
        jl             .Llt4
        vmovupd        (%rax), %ymm0
        vmulpd         %ymm4, %ymm0, %ymm0
        vmovupd        %ymm0, (%rax)
        addq           $32, %rax
        subq           $4, %rdi

.Llt4:
        cmpq           $2, %rdi
        jl             .Llt2
        vmovupd        (%rax), %xmm0           /* 2 doubles via SSE/AVX     */
        vmulpd         %xmm4, %xmm0, %xmm0
        vmovupd        %xmm0, (%rax)
        addq           $16, %rax
        subq           $2, %rdi

.Llt2:
        cmpq           $1, %rdi
        jl             .Ldone
        vmulsd         (%rax), %xmm4, %xmm0    /* last element, scalar      */
        vmovsd         %xmm0, (%rax)

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
