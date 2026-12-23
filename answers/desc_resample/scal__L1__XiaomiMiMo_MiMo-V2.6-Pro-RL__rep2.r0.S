/*
 * void scal(long n, double a, double *x);
 *
 *   x[i] <- a * x[i],  i = 0 .. n-1     (in place)
 *
 * System V AMD64 ABI:
 *   n: %rdi   a: %xmm0   x: %rsi
 * Uses only SSE2/AVX (no AVX-512), no calls, no stack frame.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4,,15

scal:
        /* ymm0 = [a, a, a, a]; xmm0 (= low half) = [a, a] for the tails.
           (AVX, not AVX2, so it also runs on AVX-only CPUs)              */
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        movq            %rdi, %rcx          /* rcx = n              */
        andq            $7, %rdi            /* rdi = n % 8 (tail)   */
        shrq            $3, %rcx            /* rcx = n / 8 (blocks) */
        je              .Ltail

        /* Main loop: 8 doubles per iteration (two YMM updates).         */
        .p2align 4
.Lloop8:
        vmovupd         (%rsi), %ymm1
        vmovupd         32(%rsi), %ymm2
        vmulpd          %ymm0, %ymm1, %ymm1
        vmulpd          %ymm0, %ymm2, %ymm2
        vmovupd         %ymm1, (%rsi)
        vmovupd         %ymm2, 32(%rsi)
        addq            $64, %rsi
        decq            %rcx
        jne             .Lloop8

        /* Tail: at most 7 elements left -> 4 + 2 + 1. (read-modify-write
           so no element is ever touched twice)                          */
.Ltail:
        cmpq            $4, %rdi
        jb              .Ltail2
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm0, %ymm1, %ymm1
        vmovupd         %ymm1, (%rsi)
        addq            $32, %rsi
        subq            $4, %rdi

.Ltail2:
        cmpq            $2, %rdi
        jb              .Ltail1
        vmovupd         (%rsi), %xmm1
        vmulpd          %xmm0, %xmm1, %xmm1
        vmovupd         %xmm1, (%rsi)
        addq            $16, %rsi
        subq            $2, %rdi

.Ltail1:
        testq           %rdi, %rdi
        je              .Ldone
        vmulsd          (%rsi), %xmm0, %xmm1
        vmovsd          %xmm1, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
