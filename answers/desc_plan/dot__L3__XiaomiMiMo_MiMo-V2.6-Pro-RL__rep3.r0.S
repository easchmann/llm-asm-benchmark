        .text
        .globl  dot
        .type   dot, @function

dot:
        /* System V AMD64 ABI:
         *   RDI = n, RSI = x, RDX = y
         *   result returned in XMM0 lane 0
         * Only caller-saved registers are used -> no prologue/epilogue,
         * no stack usage, leaf function. */

        /* ---------- Phase A: init accumulators ---------- */
        vxorpd  %ymm4, %ymm4, %ymm4        /* wide accumulator A (4 doubles) */
        vxorpd  %ymm5, %ymm5, %ymm5        /* wide accumulator B (4 doubles) */
        vxorpd  %xmm8, %xmm8, %xmm8        /* scalar tail accumulator        */

        movq    %rdi, %rcx
        shrq    $3, %rcx                   /* rcx = n / 8  (number of 8-blocks) */
        je      .Ltail                     /* skip main loop when n < 8        */

        /* ---------- Phase B: main loop, 8 elements per iteration ---------- */
.Lloop:
        vmovupd (%rsi), %ymm0              /* x[i .. i+3]   */
        vmovupd 32(%rsi), %ymm1            /* x[i+4 .. i+7] */
        vmovupd (%rdx), %ymm2              /* y[i .. i+3]   */
        vmovupd 32(%rdx), %ymm3            /* y[i+4 .. i+7] */

        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1

        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5

        addq    $64, %rsi                  /* 8 doubles * 8 bytes */
        addq    $64, %rdx
        decq    %rcx
        jne     .Lloop

        /* ---------- Phase C: tail, 4 + 2 + 1 decomposition of n mod 8 ----------
         * On entry here RSI/RDX point at element (n - r), r = n mod 8.
         * The low 3 bits of RDI (never modified) encode r.            */
.Ltail:
        testb   $4, %dil                   /* is a 4-element chunk left? */
        jz      .Lno4
        vmovupd (%rsi), %ymm6
        vmovupd (%rdx), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        addq    $32, %rsi
        addq    $32, %rdx
.Lno4:
        testb   $2, %dil                   /* is a 2-element chunk left? */
        jz      .Lno2
        vmovupd (%rsi), %xmm6
        vmovupd (%rdx), %xmm7
        vmulpd  %xmm7, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6        /* lane 0 = sum of the two products */
        vaddsd  %xmm6, %xmm8, %xmm8
        addq    $16, %rsi
        addq    $16, %rdx
.Lno2:
        testb   $1, %dil                   /* is a single element left? */
        jz      .Lno1
        vmovsd  (%rsi), %xmm9
        vmulsd  (%rdx), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
.Lno1:
        /* ---------- Phase D: horizontal reduction and return ---------- */
        vaddpd  %ymm5, %ymm4, %ymm4        /* merge the two wide accumulators */
        vextractf128 $1, %ymm4, %xmm5      /* high 4 lanes -> xmm5            */
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4        /* lane 0 = sum of all 8 lane sums */
        vaddsd  %xmm8, %xmm4, %xmm0        /* + tail, result in XMM0          */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
