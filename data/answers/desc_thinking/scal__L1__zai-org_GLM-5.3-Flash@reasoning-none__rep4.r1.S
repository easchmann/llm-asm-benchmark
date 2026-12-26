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
 * Note: one %ymm register holds 4 doubles (32 bytes),
 *       one %xmm register holds 2 doubles (16 bytes).
 *
 * Plan:
 *   - main loop: 16 doubles per iteration = 4 x 32-byte %ymm ops (128 bytes)
 *   - remainder (n % 16): chunks of 8 (2 x %ymm), 4 (1 x %ymm),
 *     2 (1 x %xmm), 1 (scalar) -- with byte advances matching the
 *     elements actually processed.
 *
 * Uses only AVX1 encodings (no AVX2/AVX-512 needed). Leaf function,
 * no calls, no stack frame (red zone only for the broadcast temp).
 */
        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /*
         * Broadcast `a` into every lane of %ymm0.
         * Stash the scalar in the (leaf-legal) red zone and use the
         * AVX1 memory-operand form of vbroadcastsd.
         */
        movsd           %xmm0, -8(%rsp)
        vbroadcastsd    -8(%rsp), %ymm0         /* %ymm0 = { a, a, a, a } */

        /* Split n into (n / 16) full blocks and a remainder of n % 16. */
        movq            %rdi, %rcx              /* %rcx = number of 16-double blocks */
        shrq            $4, %rcx
        movq            %rdi, %rdx              /* %rdx = remainder, 0 .. 15 */
        andq            $15, %rdx

        testq           %rcx, %rcx
        jz              .Ltail

        /* Main loop: 16 doubles per iteration (4 * 32 bytes = 128 bytes). */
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

        /*
         * Remainder handling. Each chunk's byte advance must match the
         * number of doubles it really scales:
         *   8 doubles = 64 bytes  = 2 x %ymm (2 x 32 bytes)
         *   4 doubles = 32 bytes  = 1 x %ymm (1 x 32 bytes)
         *   2 doubles = 16 bytes  = 1 x %xmm (1 x 16 bytes)
         *   1 double  =  8 bytes  = scalar
         */
.Ltail:
        testb           $8, %dl
        jz              .Lrem4
        vmovupd         (%rsi),   %ymm1         /* elements i+0 .. i+3 */
        vmulpd          %ymm0, %ymm1, %ymm1
        vmovupd         %ymm1, (%rsi)
        vmovupd         32(%rsi), %ymm1         /* elements i+4 .. i+7 */
        vmulpd          %ymm0, %ymm1, %ymm1
        vmovupd         %ymm1, 32(%rsi)
        addq            $64, %rsi

.Lrem4:
        testb           $4, %dl
        jz              .Lrem2
        vmovupd         (%rsi), %ymm1           /* 4 doubles = one %ymm */
        vmulpd          %ymm0, %ymm1, %ymm1     /* %ymm0 low 128 bits = { a, a } */
        vmovupd         %ymm1, (%rsi)
        addq            $32, %rsi

.Lrem2:
        testb           $2, %dl
        jz              .Lrem1
        vmovupd         (%rsi), %xmm1           /* 2 doubles = one %xmm */
        vmulpd          %xmm0, %xmm1, %xmm1
        vmovupd         %xmm1, (%rsi)
        addq            $16, %rsi

.Lrem1:
        testb           $1, %dl
        jz              .Ldone
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vmovsd          %xmm1, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
