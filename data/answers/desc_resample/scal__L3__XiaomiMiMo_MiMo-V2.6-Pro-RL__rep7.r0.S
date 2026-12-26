/* scal: x[i] *= a  for i in [0, n)
 * System V AMD64 ABI:  %rdi = n (long), %xmm0 = a (double), %rsi = x (double*)
 * Uses AVX (128/256-bit) + SSE2-compatible scalar tail.  No AVX-512, no calls.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        # ymm8 = {a, a, a, a}
        vbroadcastsd    %xmm0, %ymm8

        movq    %rdi, %rcx              # rcx = n
        shrq    $2, %rdi                # rdi = n / 4   (number of ymm blocks)
        andl    $3, %ecx                # ecx = n % 4   (scalar tail count)
        jz      .Ltail                  # fewer than 4 elements -> scalar only

        # Process one vector block first if the number of blocks is odd,
        # so the inner loop can consume 2 blocks (8 doubles) per iteration.
        testq   $1, %rdi
        jz      .Lvec_loop

        vmovupd (%rsi), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        decq    %rdi
        jz      .Ltail

        .p2align 4
.Lvec_loop:                             # 8 doubles per iteration
        vmovupd       (%rsi), %ymm1
        vmovupd     32(%rsi), %ymm2
        vmulpd   %ymm8, %ymm1, %ymm1
        vmulpd   %ymm8, %ymm2, %ymm2
        vmovupd  %ymm1,       (%rsi)
        vmovupd  %ymm2,     32(%rsi)
        addq    $64, %rsi
        subq    $2, %rdi
        jnz     .Lvec_loop

.Ltail:                                 # 0..3 elements left
        testl   %ecx, %ecx
        jz      .Ldone

.Ltail_loop:                            # scalar cleanup, one double per step
        vmovsd         (%rsi), %xmm1
        vmulsd   %xmm0, %xmm1, %xmm1
        vmovsd   %xmm1, (%rsi)
        addq    $8, %rsi
        decl    %ecx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper                      # keep upper YMM state clean for caller
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
