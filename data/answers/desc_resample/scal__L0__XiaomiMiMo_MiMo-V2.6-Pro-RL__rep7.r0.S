/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n = %rdi, a = %xmm0, x = %rdx
 *
 * x[i] = a * x[i]  for i in [0, n), n >= 1.
 * Vectorized with AVX2 (4 doubles / ymm) plus a scalar tail.
 * All memory accesses use unaligned forms, so no alignment is assumed.
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        vbroadcastsd    %xmm0, %ymm1        /* ymm1 = [a, a, a, a]        */
        movq            %rdx,  %rax         /* running pointer into x     */
        movq            %rdi,  %rcx         /* rcx = n                    */

        /* --- main loop: 8 doubles (2 x ymm) per iteration --- */
        shrq            $3, %rcx            /* rcx = n / 8                */
        testq           %rcx, %rcx
        je              .Lless8

.Lloop8:
        vmulpd          (%rax),     %ymm1, %ymm2
        vmulpd          32(%rax),   %ymm1, %ymm3
        vmovupd         %ymm2,      (%rax)
        vmovupd         %ymm3,      32(%rax)
        addq            $64, %rax
        decq            %rcx
        jne             .Lloop8

.Lless8:
        /* one more ymm block if (n & 4) != 0 */
        testb           $4, %dil
        je              .Ltail

        vmulpd          (%rax), %ymm1, %ymm2
        vmovupd         %ymm2,  (%rax)
        addq            $32, %rax

	/* --- scalar tail for the remaining n & 3 elements --- */
.Ltail:
        movq            %rdi, %rcx
        andq            $3, %rcx
        je              .Ldone

.Lloop1:
        vmulsd          (%rax), %xmm0, %xmm2
        vmovsd          %xmm2,  (%rax)
        addq            $8, %rax
        decq            %rcx
        jne             .Lloop1

.Ldone:
        vzeroupper                           /* leave no dirty upper state */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack, "", @progbits
