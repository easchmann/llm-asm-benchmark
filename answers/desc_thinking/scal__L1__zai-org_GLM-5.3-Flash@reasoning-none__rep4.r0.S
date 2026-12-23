/*
 * void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, updating x in place.
 *
 * System V AMD64:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *
 * Uses AVX (256-bit, unaligned) for the bulk of the data, SSE2 for the
 * small remainder chunks. No calls, no AVX-512.
 */
        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /*
         * Broadcast `a` into every lane of %ymm0.
         * This is a leaf function, so the 128-byte red zone below %rsp
         * is available; stash `a` there and broadcast from memory
         * (memory-operand form of vbroadcastsd is AVX1).
         */
        movsd           %xmm0, -8(%rsp)
        vbroadcastsd    -8(%rsp), %ymm0         /* %ymm0 = { a, a, a, a } */

        /* Split n into (n / 16) full blocks and a remainder of n % 16. */
        movq            %rdi, %rcx              /* %rcx = number of 16-element blocks */
        shrq            $4, %rcx
        movq            %rdi, %rdx              /* %rdx = remainder, 0 .. 15 */
        andq            $15, %rdx

        testq           %rcx, %rcx
        jz              .Ltail

        /* Main loop: 16 doubles per iteration. */
        .p2align 4
.Lloop16:
        vmovupd         0(%rsi),  %ymm1
        vmovupd         32(%rsi), %ymm2
        vmovupd         64(%rsi), %ymm3
        vmovupd         96(%rsi), %ymm4

        vmulpd          %ymm0, %ymm1, %ymm1
        vmulpd          %ymm0, %ymm2, %ymm2
        vmulpd          %ymm0, %ymm3, %ymm3
        vmulpd          %ymm0, %ymm4, %ymm4

        vmovupd         %ymm1, 0(%rsi)
        vmovupd         %ymm2, 32(%rsi)
        vmovupd         %ymm3, 64(%rsi)
        vmovupd         %ymm4, 96(%rsi)

        addq            $128, %rsi
        decq            %rcx
        jnz             .Lloop16

        /* Remainder: 8, then 4, then 2, then 1 remaining doubles. */
.Ltail:
        testb           $8, %dl
        jz              .Lrem4
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm0, %ymm1, %ymm1
        vmovupd         %ymm1, (%rsi)
        addq            $64, %rsi

.Lrem4:
        testb           $4, %dl
        jz              .Lrem2
        movupd          (%rsi), %xmm1           /* %xmm0 low 128 bits = { a, a } */
        mulpd           %xmm0, %xmm1
        movupd          %xmm1, (%rsi)
        addq            $32, %rsi

.Lrem2:
        testb           $2, %dl
        jz              .Lrem1
        movupd          (%rsi), %xmm1
        mulpd           %xmm0, %xmm1
        movupd          %xmm1, (%rsi)
        addq            $16, %rsi

.Lrem1:
        testb           $1, %dl
        jz              .Ldone
        movsd           (%rsi), %xmm1
        mulsd           %xmm0, %xmm1
        movsd           %xmm1, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
