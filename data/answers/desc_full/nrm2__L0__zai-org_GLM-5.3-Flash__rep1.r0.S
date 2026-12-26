        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* rdi = n, rsi = x, result in xmm0 */

        /* acc = 0.0 (zero extends to ymm0) */
        vpxor   %xmm0, %xmm0, %xmm0

        movq    %rdi, %rax              /* remaining count */

        /* ---- main loop: 8 doubles per iteration (AVX, 256-bit) ---- */
        cmpq    $8, %rax
        jl      .Ltail8

.Lloop8:
        vmovupd    (%rsi), %ymm1
        vmovupd    32(%rsi), %ymm2
        vmulpd     %ymm1, %ymm1, %ymm1
        vmulpd     %ymm2, %ymm2, %ymm2
        vaddpd     %ymm1, %ymm0, %ymm0
        vaddpd     %ymm2, %ymm0, %ymm0
        addq       $64, %rsi
        subq       $8, %rax
        cmpq       $8, %rax
        jge        .Lloop8

.Ltail8:
        /* reduce ymm0 (two 128-bit lanes) into xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd       %xmm1, %xmm0, %xmm0

        /* ---- mid loop: 2 doubles per iteration (SSE2, 128-bit) ---- */
        cmpq    $2, %rax
        jl      .Ltail

.Lloop2:
        movupd  (%rsi), %xmm1
        mulpd   %xmm1, %xmm1
        addpd   %xmm1, %xmm0
        addq    $16, %rsi
        subq    $2, %rax
        cmpq    $2, %rax
        jge     .Lloop2

.Ltail:
        /* ---- scalar tail: 1 double per iteration ---- */
        testq   %rax, %rax
        je      .Ldone

.Lloop1:
        movsd   (%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        subq    $1, %rax
        jne     .Lloop1

.Ldone:
        sqrtsd  %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
